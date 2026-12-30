import { computeSlaDeadlines, createNotification } from '../db/database.js';
import { requireAuth, requireRoles } from '../middleware/auth.js';
import { HttpError, nowIso, readJsonBody, requireFields, sendJson } from '../utils/http.js';

const DEFAULT_MEDIA_SETTINGS = {
  retention_days: 60,
  warn_days: 7,
  max_file_bytes: 512000, // 500 KB max per compressed image
};

function loadMediaSettings(db) {
  const row = db.prepare("SELECT value_json FROM app_settings WHERE key = 'media_settings'").get();
  if (!row) return { ...DEFAULT_MEDIA_SETTINGS };
  try {
    const parsed = JSON.parse(row.value_json);
    return {
      retention_days: Math.max(7, Math.min(365, Number(parsed.retention_days || DEFAULT_MEDIA_SETTINGS.retention_days))),
      warn_days: Math.max(1, Math.min(30, Number(parsed.warn_days || DEFAULT_MEDIA_SETTINGS.warn_days))),
      max_file_bytes: DEFAULT_MEDIA_SETTINGS.max_file_bytes,
    };
  } catch {
    return { ...DEFAULT_MEDIA_SETTINGS };
  }
}

function saveMediaSettings(db, input) {
  const current = loadMediaSettings(db);
  const next = {
    retention_days: Math.max(7, Math.min(365, Number(input.retention_days ?? current.retention_days))),
    warn_days: Math.max(1, Math.min(30, Number(input.warn_days ?? current.warn_days))),
    max_file_bytes: DEFAULT_MEDIA_SETTINGS.max_file_bytes,
  };
  db.prepare(`
    INSERT INTO app_settings (key, value_json, updated_at)
    VALUES ('media_settings', ?, ?)
    ON CONFLICT(key) DO UPDATE SET value_json = excluded.value_json, updated_at = excluded.updated_at
  `).run(JSON.stringify(next), nowIso());
  return next;
}

function getClientForUser(db, userId) {
  return db.prepare('SELECT * FROM clients WHERE employee_id = ?').get(userId);
}

export function registerClientRoutes(router) {
  // Client profile (company name, branches, responsible contacts)
  router.get('/api/client/profile', requireAuth, (ctx) => {
    const client = getClientForUser(ctx.db, ctx.user.id);
    if (!client) {
      throw new HttpError(404, 'لا يوجد ملف عميل مرتبط بهذا الحساب');
    }
    const branches = ctx.db
      .prepare('SELECT * FROM client_branches WHERE client_id = ? ORDER BY id ASC')
      .all(client.id);
    const contacts = ctx.db
      .prepare(`
        SELECT c.*, b.name AS branch_name
        FROM client_contacts c
        LEFT JOIN client_branches b ON b.id = c.branch_id
        WHERE c.client_id = ?
        ORDER BY c.id ASC
      `)
      .all(client.id);
    sendJson(ctx.res, 200, { client, branches, contacts });
  });

  router.post('/api/client/branches', requireAuth, async (ctx) => {
    const client = getClientForUser(ctx.db, ctx.user.id);
    if (!client) throw new HttpError(403, 'هذا المسار مخصص للعملاء فقط');
    const body = await readJsonBody(ctx.req);
    requireFields(body, ['name']);
    const now = nowIso();
    const info = ctx.db
      .prepare('INSERT INTO client_branches (client_id, name, address, lat, lng, created_at) VALUES (?, ?, ?, ?, ?, ?)')
      .run(
        client.id,
        String(body.name).trim(),
        String(body.address || '').trim(),
        body.lat !== undefined && body.lat !== null ? Number(body.lat) : null,
        body.lng !== undefined && body.lng !== null ? Number(body.lng) : null,
        now
      );
    ctx.db
      .prepare('UPDATE clients SET branch_count = (SELECT COUNT(*) FROM client_branches WHERE client_id = ?) WHERE id = ?')
      .run(client.id, client.id);
    const branch = ctx.db.prepare('SELECT * FROM client_branches WHERE id = ?').get(Number(info.lastInsertRowid));
    sendJson(ctx.res, 201, { branch });
  });

  router.post('/api/client/contacts', requireAuth, async (ctx) => {
    const client = getClientForUser(ctx.db, ctx.user.id);
    if (!client) throw new HttpError(403, 'هذا المسار مخصص للعملاء فقط');
    const body = await readJsonBody(ctx.req);
    requireFields(body, ['full_name']);
    const now = nowIso();
    const info = ctx.db
      .prepare('INSERT INTO client_contacts (client_id, branch_id, full_name, phone, role_label, created_at) VALUES (?, ?, ?, ?, ?, ?)')
      .run(
        client.id,
        body.branch_id ? Number(body.branch_id) : null,
        String(body.full_name).trim(),
        String(body.phone || '').trim(),
        String(body.role_label || 'مسؤول فرع').trim(),
        now
      );
    const contact = ctx.db.prepare('SELECT * FROM client_contacts WHERE id = ?').get(Number(info.lastInsertRowid));
    sendJson(ctx.res, 201, { contact });
  });

  // Client maintenance tickets
  router.get('/api/client/tickets', requireAuth, (ctx) => {
    const tickets = ctx.db
      .prepare(`
        SELECT t.id, t.ticket_number, t.title, t.description, t.priority, t.status, t.field_status,
               t.client_branch_name, t.client_contact_name, t.client_address,
               t.preferred_date, t.preferred_time, t.appointment_status, t.appointment_note,
               s.full_name AS accepted_by_name,
               a.full_name AS technician_name,
               (SELECT COUNT(*) FROM task_media m WHERE m.ticket_id = t.id AND m.deleted_at IS NULL) AS media_count,
               t.created_at, t.updated_at
        FROM tickets t
        LEFT JOIN employees s ON s.id = t.supervisor_id
        LEFT JOIN employees a ON a.id = t.assignee_id
        WHERE t.created_by = ?
        ORDER BY t.created_at DESC
      `)
      .all(ctx.user.id);
    sendJson(ctx.res, 200, { tickets });
  });

  router.post('/api/client/tickets', requireAuth, async (ctx) => {
    const client = getClientForUser(ctx.db, ctx.user.id);
    const body = await readJsonBody(ctx.req);
    requireFields(body, ['title', 'description']);

    const settings = loadMediaSettings(ctx.db);
    const priority = ['low', 'medium', 'high', 'critical'].includes(body.priority) ? body.priority : 'medium';
    const createdAt = new Date();
    const sla = computeSlaDeadlines(priority, createdAt);
    const last = ctx.db.prepare('SELECT COALESCE(MAX(id), 0) AS max_id FROM tickets').get();
    const ticketNumber = `TK-${2041 + Number(last.max_id)}`;

    let branch = null;
    if (body.branch_id && client) {
      branch = ctx.db
        .prepare('SELECT * FROM client_branches WHERE id = ? AND client_id = ?')
        .get(Number(body.branch_id), client.id);
    }
    const branchName = String(body.branch_name || branch?.name || 'الفرع الرئيسي').trim();
    const address = String(body.client_address || branch?.address || '').trim();
    const contactName = String(body.contact_name || ctx.user.full_name).trim();
    const preferredDate = String(body.preferred_date || '').slice(0, 10);
    const preferredTime = String(body.preferred_time || '').trim();
    const appointmentStatus = preferredTime === 'urgent' ? 'urgent' : (preferredDate ? 'pending' : 'none');

    const info = ctx.db
      .prepare(`
        INSERT INTO tickets
          (ticket_number, title, description, category, priority, status, field_status,
           requester_name, requester_contact, client_address, client_lat, client_lng,
           client_branch_name, client_contact_name,
           preferred_date, preferred_time, appointment_status, appointment_note,
           created_by, sla_response_due_at, sla_resolve_due_at, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, 'open', 'assigned', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, '', ?, ?, ?, ?, ?)
      `)
      .run(
        ticketNumber,
        String(body.title).trim(),
        String(body.description).trim(),
        String(body.category || 'طلب صيانة عميل').trim(),
        priority,
        client ? client.company_name : ctx.user.full_name,
        ctx.user.phone || '',
        address,
        branch?.lat ?? null,
        branch?.lng ?? null,
        branchName,
        contactName,
        preferredDate,
        preferredTime,
        appointmentStatus,
        ctx.user.id,
        sla.slaResponseDueAt,
        sla.slaResolveDueAt,
        createdAt.toISOString(),
        createdAt.toISOString()
      );
    const ticketId = Number(info.lastInsertRowid);

    // Optional compressed fault photo attachment(s)
    const attachments = Array.isArray(body.attachments) ? body.attachments : [];
    const expiresAt = new Date(createdAt.getTime() + settings.retention_days * 86_400_000).toISOString();
    let mediaCount = 0;
    for (const att of attachments.slice(0, 5)) {
      if (!att || !att.file_name) continue;
      const base64 = String(att.base64_data || '');
      const approxBytes = att.size_bytes
        ? Number(att.size_bytes)
        : Math.round((base64.length * 3) / 4);
      if (approxBytes > settings.max_file_bytes) {
        throw new HttpError(413, `حجم الصورة "${att.file_name}" يتجاوز الحد المضغوط المسموح (${Math.round(settings.max_file_bytes / 1024)} KB).`);
      }
      ctx.db
        .prepare(`
          INSERT INTO task_media
            (ticket_id, client_id, branch_name, uploader_id, file_name, mime_type, size_bytes, base64_data, created_at, expires_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        `)
        .run(
          ticketId,
          client?.id || null,
          branchName,
          ctx.user.id,
          String(att.file_name).trim(),
          String(att.mime_type || 'image/jpeg').trim(),
          approxBytes,
          base64,
          createdAt.toISOString(),
          expiresAt
        );
      mediaCount += 1;
    }

    const managers = ctx.db
      .prepare("SELECT id FROM employees WHERE role IN ('admin', 'supervisor') AND status != 'inactive'")
      .all();
    const apptText = preferredTime === 'urgent'
      ? ' • طارئ فوراً'
      : (preferredDate ? ` • الموعد: ${preferredDate} ${preferredTime}` : '');
    for (const m of managers) {
      createNotification(ctx.db, {
        employeeId: m.id,
        title: `طلب صيانة جديد من عميل (${ticketNumber})`,
        body: `${client?.company_name || ctx.user.full_name} — ${branchName}: ${String(body.title).trim()}${apptText}`,
        kind: priority === 'critical' || preferredTime === 'urgent' ? 'sla' : 'ticket',
        referenceId: ticketId,
      });
    }

    const ticket = ctx.db.prepare('SELECT * FROM tickets WHERE id = ?').get(ticketId);
    sendJson(ctx.res, 201, {
      ticket: { ...ticket, media_count: mediaCount },
      message: 'تم إرسال طلب الصيانة وتحديد الموعد بنجاح وسيتم متابعته من قِبل الفريق الفني.',
    });
  });

  // Supervisor/Admin confirms or reschedules client maintenance appointment
  router.patch('/api/client/tickets/:id/appointment', requireAuth, requireRoles('admin', 'supervisor'), async (ctx) => {
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM tickets WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'الطلب غير موجود');
    const body = await readJsonBody(ctx.req);
    const nextDate = String(body.preferred_date ?? existing.preferred_date ?? '').slice(0, 10);
    const nextTime = String(body.preferred_time ?? existing.preferred_time ?? '').trim();
    const nextStatus = ['confirmed', 'rescheduled', 'pending'].includes(body.appointment_status)
      ? body.appointment_status
      : 'confirmed';
    const note = String(body.appointment_note || '').trim();

    ctx.db
      .prepare(`
        UPDATE tickets
        SET preferred_date = ?, preferred_time = ?, appointment_status = ?, appointment_note = ?,
            supervisor_id = COALESCE(supervisor_id, ?), updated_at = ?
        WHERE id = ?
      `)
      .run(nextDate, nextTime, nextStatus, note, ctx.user.id, nowIso(), id);

    if (existing.created_by) {
      createNotification(ctx.db, {
        employeeId: existing.created_by,
        title: nextStatus === 'rescheduled' ? 'تم اقتراح موعد صيانة بديل' : 'تم تأكيد موعد الصيانة',
        body: `${existing.ticket_number}: ${nextDate} الساعة ${nextTime}${note ? ` — ${note}` : ''}`,
        kind: 'ticket',
        referenceId: id,
      });
    }

    const updated = ctx.db.prepare('SELECT * FROM tickets WHERE id = ?').get(id);
    sendJson(ctx.res, 200, { ticket: updated, message: 'تم تحديث موعد الصيانة وإشعار العميل' });
  });

  // Media retention, warning & structured backup manifest (Admin only)
  router.get('/api/media/stats', requireAuth, requireRoles('admin'), (ctx) => {
    const settings = loadMediaSettings(ctx.db);
    const now = new Date();
    const warnThreshold = new Date(now.getTime() + settings.warn_days * 86_400_000).toISOString();

    const active = ctx.db
      .prepare('SELECT COUNT(*) AS cnt, COALESCE(SUM(size_bytes), 0) AS bytes FROM task_media WHERE deleted_at IS NULL')
      .get();
    const expiring = ctx.db
      .prepare('SELECT COUNT(*) AS cnt, COALESCE(SUM(size_bytes), 0) AS bytes FROM task_media WHERE deleted_at IS NULL AND expires_at <= ? AND expires_at > ?')
      .get(warnThreshold, now.toISOString());
    const expired = ctx.db
      .prepare('SELECT COUNT(*) AS cnt, COALESCE(SUM(size_bytes), 0) AS bytes FROM task_media WHERE deleted_at IS NULL AND expires_at <= ?')
      .get(now.toISOString());
    const cleaned = ctx.db
      .prepare('SELECT COUNT(*) AS cnt FROM task_media WHERE deleted_at IS NOT NULL')
      .get();

    sendJson(ctx.res, 200, {
      settings,
      totalFiles: active.cnt || 0,
      totalBytes: active.bytes || 0,
      expiringSoonCount: expiring.cnt || 0,
      expiringSoonBytes: expiring.bytes || 0,
      expiredCount: expired.cnt || 0,
      expiredBytes: expired.bytes || 0,
      cleanedCount: cleaned.cnt || 0,
    });
  });

  router.put('/api/media/settings', requireAuth, requireRoles('admin'), async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const next = saveMediaSettings(ctx.db, body);
    sendJson(ctx.res, 200, { settings: next, message: 'تم حفظ إعدادات الاحتفاظ بالصور والأرشفة' });
  });

  router.post('/api/media/notify-expiring', requireAuth, requireRoles('admin'), (ctx) => {
    const settings = loadMediaSettings(ctx.db);
    const now = new Date();
    const warnThreshold = new Date(now.getTime() + settings.warn_days * 86_400_000).toISOString();
    const row = ctx.db
      .prepare('SELECT COUNT(*) AS cnt, COALESCE(SUM(size_bytes), 0) AS bytes FROM task_media WHERE deleted_at IS NULL AND expires_at <= ?')
      .get(warnThreshold);
    const count = Number(row.cnt || 0);
    const kb = Math.round(Number(row.bytes || 0) / 1024);

    if (count > 0) {
      const admins = ctx.db.prepare("SELECT id FROM employees WHERE role = 'admin'").all();
      for (const a of admins) {
        createNotification(ctx.db, {
          employeeId: a.id,
          title: 'تذكير: أرشفة الصور قبل حذف الذاكرة',
          body: `يوجد ${count} صورة/ملف (${kb} KB) تقترب من انتهاء مدة الحفظ (${settings.retention_days} يوماً). يُنصح بعمل نسخة احتياطية مؤرشفة الآن.`,
          kind: 'info',
          referenceId: null,
        });
      }
    }
    sendJson(ctx.res, 200, {
      expiringCount: count,
      expiringKb: kb,
      message: count > 0
        ? `تم إرسال تنبيه أرشفة لمدير النظام (${count} ملفات).`
        : 'لا توجد ملفات قريبة من الانتهاء حالياً.',
    });
  });

  // Organized backup manifest grouped by Date -> Branch Name with full audit trail
  router.get('/api/media/backup-manifest', requireAuth, requireRoles('admin'), (ctx) => {
    const rows = ctx.db
      .prepare(`
        SELECT m.id, m.file_name, m.mime_type, m.size_bytes, m.created_at, m.expires_at,
               m.branch_name, m.deleted_at,
               t.ticket_number, t.title AS ticket_title, t.requester_name,
               req.full_name AS requested_by,
               sup.full_name AS accepted_by,
               tech.full_name AS technician_name
        FROM task_media m
        LEFT JOIN tickets t ON t.id = m.ticket_id
        LEFT JOIN employees req ON req.id = m.uploader_id
        LEFT JOIN employees sup ON sup.id = t.supervisor_id
        LEFT JOIN employees tech ON tech.id = t.assignee_id
        WHERE m.deleted_at IS NULL
        ORDER BY m.created_at DESC
      `)
      .all();

    const archive = {};
    for (const r of rows) {
      const dateKey = String(r.created_at || '').slice(0, 10) || 'unknown-date';
      const branchKey = r.branch_name || 'فرع غير محدد';
      if (!archive[dateKey]) archive[dateKey] = {};
      if (!archive[dateKey][branchKey]) archive[dateKey][branchKey] = [];
      archive[dateKey][branchKey].push({
        media_id: r.id,
        ticket_number: r.ticket_number,
        ticket_title: r.ticket_title,
        client_name: r.requester_name,
        requested_by: r.requested_by || r.requester_name || 'غير محدد',
        accepted_by: r.accepted_by || 'لم يُقبل بعد',
        technician_name: r.technician_name || 'غير مسند',
        file_name: r.file_name,
        size_bytes: r.size_bytes,
        created_at: r.created_at,
        expires_at: r.expires_at,
      });
    }

    sendJson(ctx.res, 200, {
      generated_at: nowIso(),
      total_files: rows.length,
      archive,
    });
  });

  router.post('/api/media/cleanup', requireAuth, requireRoles('admin'), (ctx) => {
    const now = nowIso();
    const res = ctx.db
      .prepare("UPDATE task_media SET base64_data = '', deleted_at = ?, archived_at = COALESCE(archived_at, ?) WHERE deleted_at IS NULL AND expires_at <= ?")
      .run(now, now, now);
    sendJson(ctx.res, 200, {
      deletedCount: Number(res.changes || 0),
      message: `تم تنظيف ${res.changes || 0} صورة/ملف منتهي الصلاحية مع الاحتفاظ الكامل بجميع بيانات المهام والتقارير.`,
    });
  });
}
