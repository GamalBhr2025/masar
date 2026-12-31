import fs from 'node:fs';
import path from 'node:path';
import { requireAuth, requireRoles } from '../middleware/auth.js';
import { getLicenseStatus } from '../utils/license.js';
import { HttpError, nowIso, readJsonBody, sendJson, setCorsHeaders } from '../utils/http.js';

function createNotificationLocal(db, { employeeId, title, body, kind = 'system', referenceId = null }) {
  db.prepare(`
    INSERT INTO notifications (employee_id, title, body, kind, reference_id, is_read, created_at)
    VALUES (?, ?, ?, ?, ?, 0, ?)
  `).run(employeeId, title, body, kind, referenceId, nowIso());
}

function notifyManagers(db, title, body, kind = 'info', referenceId = null) {
  const mgrs = db.prepare("SELECT id FROM employees WHERE role IN ('admin', 'supervisor') AND status = 'active'").all();
  for (const m of mgrs) {
    createNotificationLocal(db, { employeeId: m.id, title, body, kind, referenceId });
  }
}

function escapeHtml(value) {
  return String(value ?? '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}

function csvCell(value) {
  const str = String(value ?? '').replaceAll('"', '""');
  return `"${str}"`;
}

function sendCsv(res, filename, headers, rows) {
  setCorsHeaders(res);
  const lines = [headers.map(csvCell).join(',')];
  for (const row of rows) {
    lines.push(row.map(csvCell).join(','));
  }
  const bom = '\uFEFF';
  const payload = bom + lines.join('\r\n');
  res.writeHead(200, {
    'Content-Type': 'text/csv; charset=utf-8',
    'Content-Disposition': `attachment; filename="${filename}"`,
    'Content-Length': Buffer.byteLength(payload, 'utf8'),
  });
  res.end(payload);
}

function sendHtml(res, status, html) {
  setCorsHeaders(res);
  res.writeHead(status, {
    'Content-Type': 'text/html; charset=utf-8',
    'Content-Length': Buffer.byteLength(html, 'utf8'),
  });
  res.end(html);
}

function getBackupDir() {
  const base = process.env.DATA_DIR || path.resolve(process.cwd(), 'data');
  return path.join(base, 'backups');
}

function resolveCurrentDbPath(db) {
  try {
    const rows = db.prepare('PRAGMA database_list').all();
    const main = rows.find((r) => r.name === 'main');
    return main?.file || '';
  } catch {
    return '';
  }
}

export function registerExtrasRoutes(router) {
  // 1) Push Notification readiness: register/update FCM device token
  router.post('/api/notifications/device-token', requireAuth, async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const token = String(body.token || '').trim();
    const platform = String(body.platform || 'android').trim().toLowerCase();
    if (!token || token.length < 8) {
      throw new HttpError(400, 'رمز الجهاز (token) غير صالح');
    }
    const now = nowIso();
    ctx.db.prepare(`
      INSERT INTO device_tokens (employee_id, token, platform, updated_at)
      VALUES (?, ?, ?, ?)
      ON CONFLICT(token) DO UPDATE SET
        employee_id = excluded.employee_id,
        platform = excluded.platform,
        updated_at = excluded.updated_at
    `).run(ctx.user.id, token, platform, now);

    sendJson(ctx.res, 200, { saved: true, platform, updated_at: now });
  });

  // 2) Client E-Signature + 1-5 Star Rating on a ticket
  router.post('/api/tickets/:id/sign-and-rate', requireAuth, async (ctx) => {
    const ticketId = Number(ctx.params.id);
    const ticket = ctx.db.prepare('SELECT * FROM tickets WHERE id = ?').get(ticketId);
    if (!ticket) throw new HttpError(404, 'المهمة غير موجودة');

    const body = await readJsonBody(ctx.req, 2 * 1024 * 1024);
    const rating = Number(body.rating);
    if (!Number.isFinite(rating) || rating < 1 || rating > 5) {
      throw new HttpError(400, 'يجب اختيار تقييم من 1 إلى 5 نجوم');
    }
    const feedback = String(body.feedback || '').trim();
    const signature = String(body.signature_text || body.signature_base64 || '').trim();
    if (!signature) {
      throw new HttpError(400, 'يرجى إدخال التوقيع الإلكتروني أو اسم المعتمد');
    }

    const signedAt = nowIso();
    ctx.db.prepare(`
      UPDATE tickets
      SET client_rating = ?, client_feedback = ?, client_signature = ?, signed_at = ?, updated_at = ?
      WHERE id = ?
    `).run(Math.round(rating), feedback, signature, signedAt, signedAt, ticketId);

    const stars = '★'.repeat(Math.round(rating)) + '☆'.repeat(5 - Math.round(rating));
    if (ticket.assignee_id) {
      createNotificationLocal(ctx.db, {
        employeeId: ticket.assignee_id,
        title: `تقييم جديد للمهمة ${ticket.ticket_number} (${stars})`,
        body: feedback || 'تم توقيع استلام المهمة من العميل.',
        kind: 'evaluation',
        referenceId: ticketId,
      });
    }
    notifyManagers(
      ctx.db,
      `توقيع وتقييم عميل — ${ticket.ticket_number}`,
      `${stars}${feedback ? ` — ${feedback}` : ''}`,
      'evaluation',
      ticketId
    );

    const updated = ctx.db.prepare('SELECT * FROM tickets WHERE id = ?').get(ticketId);
    sendJson(ctx.res, 200, {
      ticket: updated,
      message: 'تم حفظ التوقيع الإلكتروني وتقييم الخدمة بنجاح',
    });
  });

  // 3) Printable Arabic RTL Official HTML Maintenance Report
  router.get('/api/tickets/:id/report-html', (ctx) => {
    const ticketId = Number(ctx.params.id);
    const ticket = ctx.db.prepare(`
      SELECT t.*,
             e.full_name AS assignee_name,
             s.full_name AS supervisor_name,
             d.name AS department_name
      FROM tickets t
      LEFT JOIN employees e ON e.id = t.assignee_id
      LEFT JOIN employees s ON s.id = t.supervisor_id
      LEFT JOIN departments d ON d.id = t.department_id
      WHERE t.id = ?
    `).get(ticketId);
    if (!ticket) throw new HttpError(404, 'المهمة غير موجودة');

    const visits = ctx.db.prepare(`
      SELECT v.*, e.full_name AS technician_name
      FROM task_visits v
      LEFT JOIN employees e ON e.id = v.employee_id
      WHERE v.ticket_id = ?
      ORDER BY v.id ASC
    `).all(ticketId);

    const reports = ctx.db.prepare(`
      SELECT r.*, e.full_name AS author_name
      FROM task_reports r
      LEFT JOIN employees e ON e.id = r.author_id
      WHERE r.ticket_id = ?
      ORDER BY r.created_at ASC
    `).all(ticketId);

    const lic = getLicenseStatus(ctx.db);
    const companyName = lic.company_name || 'مسار — إدارة الصيانة والدعم الفني';
    const ratingVal = Number(ticket.client_rating || 0);
    const ratingStr = ratingVal > 0 ? `${'★'.repeat(ratingVal)}${'☆'.repeat(5 - ratingVal)} (${ratingVal}/5)` : 'لم يتم التقييم بعد';
    const isSigDataUrl = String(ticket.client_signature || '').startsWith('data:image/');

    const visitRows = visits.length
      ? visits
          .map(
            (v, idx) => `
          <tr>
            <td>${idx + 1}</td>
            <td>${escapeHtml(v.technician_name || '—')}</td>
            <td>${escapeHtml((v.created_at || '').slice(0, 16).replace('T', ' ') || '—')}</td>
            <td>${escapeHtml(v.duration_minutes || 0)} دقيقة</td>
            <td>${escapeHtml(v.postpone_reason || v.outcome || '—')}</td>
          </tr>`
          )
          .join('')
      : '<tr><td colspan="5" style="text-align:center;color:#64748b;">لا توجد زيارات مسجلة بعد</td></tr>';

    const reportRows = reports.length
      ? reports
          .map(
            (r) => `
          <div class="box">
            <strong>${escapeHtml(r.author_name || 'فني')}</strong>
            <span class="muted"> — ${escapeHtml(r.created_at || '')}</span>
            <p>${escapeHtml(r.summary || r.content || r.body || '')}</p>
          </div>`
          )
          .join('')
      : '<p class="muted">لا توجد تقارير فنية مسجلة لهذه المهمة.</p>';

    const html = `<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>تقرير صيانة — ${escapeHtml(ticket.ticket_number)}</title>
  <style>
    body { font-family: system-ui, -apple-system, "Segoe UI", Tahoma, sans-serif; background: #f1f5f9; color: #0f172a; margin: 0; padding: 24px; }
    .sheet { max-width: 820px; margin: 0 auto; background: #fff; border-radius: 16px; padding: 28px; box-shadow: 0 10px 30px rgba(15,23,42,.08); }
    .header { display: flex; justify-content: space-between; align-items: center; border-bottom: 2px solid #0f766e; padding-bottom: 14px; margin-bottom: 18px; }
    .brand { font-size: 20px; font-weight: 800; color: #0f766e; }
    .meta { display: grid; grid-template-columns: repeat(2, 1fr); gap: 10px; background: #f8fafc; padding: 14px; border-radius: 12px; margin-bottom: 18px; }
    .meta div { font-size: 13px; }
    h3 { margin: 18px 0 8px; color: #0f766e; font-size: 15px; }
    table { width: 100%; border-collapse: collapse; font-size: 13px; }
    th, td { border: 1px solid #e2e8f0; padding: 8px; text-align: right; }
    th { background: #ecfdf5; color: #065f46; }
    .box { background: #f8fafc; border-right: 4px solid #0f766e; padding: 10px 12px; border-radius: 8px; margin-bottom: 8px; }
    .sig { margin-top: 22px; display: flex; justify-content: space-between; gap: 16px; }
    .sig-card { flex: 1; border: 1px dashed #94a3b8; border-radius: 12px; padding: 14px; }
    .muted { color: #64748b; font-size: 12px; }
    .print-btn { background: #0f766e; color: #fff; border: 0; padding: 10px 18px; border-radius: 10px; font-weight: 700; cursor: pointer; }
    @media print { body { background: #fff; padding: 0; } .sheet { box-shadow: none; } .print-btn { display: none; } }
  </style>
</head>
<body>
  <div class="sheet">
    <div class="header">
      <div>
        <div class="brand">${escapeHtml(companyName)}</div>
        <div class="muted">تقرير صيانة رسمي معتمد</div>
      </div>
      <button class="print-btn" onclick="window.print()">طباعة / حفظ PDF</button>
    </div>

    <div class="meta">
      <div><strong>رقم المهمة:</strong> ${escapeHtml(ticket.ticket_number)}</div>
      <div><strong>الحالة:</strong> ${escapeHtml(ticket.status)}</div>
      <div><strong>العنوان:</strong> ${escapeHtml(ticket.title)}</div>
      <div><strong>العميل / الجهة:</strong> ${escapeHtml(ticket.requester_name)}</div>
      <div><strong>القسم:</strong> ${escapeHtml(ticket.department_name || '—')}</div>
      <div><strong>الفني المكلف:</strong> ${escapeHtml(ticket.assignee_name || 'غير معين')}</div>
      <div><strong>المشرف:</strong> ${escapeHtml(ticket.supervisor_name || '—')}</div>
      <div><strong>تقييم العميل:</strong> ${escapeHtml(ratingStr)}</div>
    </div>

    <h3>تفاصيل العطل والعمل المطلوب</h3>
    <div class="box">${escapeHtml(ticket.description || '—')}</div>

    <h3>سجل الزيارات (${visits.length})</h3>
    <table>
      <thead><tr><th>#</th><th>الفني</th><th>التاريخ</th><th>المدة</th><th>الملاحظات</th></tr></thead>
      <tbody>${visitRows}</tbody>
    </table>

    <h3>التقارير الفنية (${reports.length})</h3>
    ${reportRows}

    <div class="sig">
      <div class="sig-card">
        <strong>اعتماد الفني / المشرف</strong>
        <p>${escapeHtml(ticket.assignee_name || '—')}</p>
        <div class="muted">تاريخ الإصدار: ${escapeHtml(nowIso().slice(0, 10))}</div>
      </div>
      <div class="sig-card">
        <strong>توقيع العميل واستلام الخدمة</strong>
        ${
          isSigDataUrl
            ? `<img src="${escapeHtml(ticket.client_signature)}" alt="signature" style="max-height:70px;display:block;margin-top:8px;" />`
            : `<p style="font-size:18px;font-weight:700;color:#0f766e;">${escapeHtml(ticket.client_signature || 'لم يتم التوقيع بعد')}</p>`
        }
        ${ticket.client_feedback ? `<div class="muted">${escapeHtml(ticket.client_feedback)}</div>` : ''}
        <div class="muted">${ticket.signed_at ? `تم التوقيع: ${escapeHtml(ticket.signed_at)}` : ''}</div>
      </div>
    </div>
  </div>
</body>
</html>`;
    sendHtml(ctx.res, 200, html);
  });

  // 4) Spare Parts Inventory
  router.get('/api/inventory', requireAuth, (ctx) => {
    const lowOnly = ctx.query.low_only === '1' || ctx.query.low_only === 'true';
    const items = lowOnly
      ? ctx.db.prepare('SELECT * FROM inventory_items WHERE quantity <= min_quantity ORDER BY quantity ASC, name ASC').all()
      : ctx.db.prepare('SELECT * FROM inventory_items ORDER BY (quantity <= min_quantity) DESC, name ASC').all();
    const mapped = items.map((i) => ({ ...i, is_low_stock: Number(i.quantity) <= Number(i.min_quantity) }));
    sendJson(ctx.res, 200, {
      items: mapped,
      low_stock_count: mapped.filter((i) => i.is_low_stock).length,
    });
  });

  router.post('/api/inventory', requireAuth, requireRoles('admin', 'supervisor'), async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const sku = String(body.sku || `SP-${Date.now().toString().slice(-5)}`).trim().toUpperCase();
    const name = String(body.name || '').trim();
    if (!name) throw new HttpError(400, 'اسم الصنف مطلوب');
    const category = String(body.category || 'قطع غيار').trim();
    const quantity = Math.max(0, Number(body.quantity ?? 0));
    const minQuantity = Math.max(0, Number(body.min_quantity ?? 3));
    const unitPrice = Math.max(0, Number(body.unit_price ?? 0));
    const unitLabel = String(body.unit_label || 'قطعة').trim();
    const now = nowIso();

    const info = ctx.db.prepare(`
      INSERT INTO inventory_items (sku, name, category, quantity, min_quantity, unit_price, unit_label, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    `).run(sku, name, category, quantity, minQuantity, unitPrice, unitLabel, now);

    const item = ctx.db.prepare('SELECT * FROM inventory_items WHERE id = ?').get(Number(info.lastInsertRowid));
    if (quantity <= minQuantity) {
      notifyManagers(ctx.db, `تنبيه نقص مخزون: ${name}`, `الكمية الحالية (${quantity}) أقل من أو تساوي الحد الأدنى (${minQuantity}).`, 'info', item.id);
    }
    sendJson(ctx.res, 201, { item: { ...item, is_low_stock: quantity <= minQuantity } });
  });

  router.patch('/api/inventory/:id', requireAuth, requireRoles('admin', 'supervisor'), async (ctx) => {
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM inventory_items WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'الصنف غير موجود');
    const body = await readJsonBody(ctx.req);
    const name = body.name !== undefined ? String(body.name).trim() : existing.name;
    const category = body.category !== undefined ? String(body.category).trim() : existing.category;
    const quantity = body.quantity !== undefined ? Math.max(0, Number(body.quantity)) : existing.quantity;
    const minQuantity = body.min_quantity !== undefined ? Math.max(0, Number(body.min_quantity)) : existing.min_quantity;
    const unitPrice = body.unit_price !== undefined ? Math.max(0, Number(body.unit_price)) : existing.unit_price;
    const unitLabel = body.unit_label !== undefined ? String(body.unit_label).trim() : existing.unit_label;

    ctx.db.prepare(`
      UPDATE inventory_items
      SET name = ?, category = ?, quantity = ?, min_quantity = ?, unit_price = ?, unit_label = ?, updated_at = ?
      WHERE id = ?
    `).run(name, category, quantity, minQuantity, unitPrice, unitLabel, nowIso(), id);

    const updated = ctx.db.prepare('SELECT * FROM inventory_items WHERE id = ?').get(id);
    const isLow = Number(updated.quantity) <= Number(updated.min_quantity);
    if (isLow) {
      notifyManagers(ctx.db, `تنبيه نقص مخزون: ${updated.name}`, `المتبقي ${updated.quantity} ${updated.unit_label} (الحد الأدنى ${updated.min_quantity}).`, 'info', id);
    }
    sendJson(ctx.res, 200, { item: { ...updated, is_low_stock: isLow } });
  });

  router.post('/api/inventory/:id/adjust', requireAuth, async (ctx) => {
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM inventory_items WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'الصنف غير موجود');
    const body = await readJsonBody(ctx.req);
    const delta = Number(body.delta || 0);
    if (!Number.isFinite(delta) || delta === 0) {
      throw new HttpError(400, 'قيمة التعديل (delta) غير صالحة');
    }
    const newQty = Math.max(0, Number(existing.quantity) + Math.round(delta));
    ctx.db.prepare('UPDATE inventory_items SET quantity = ?, updated_at = ? WHERE id = ?').run(newQty, nowIso(), id);

    const updated = ctx.db.prepare('SELECT * FROM inventory_items WHERE id = ?').get(id);
    const isLow = newQty <= Number(updated.min_quantity);
    if (isLow && delta < 0) {
      notifyManagers(
        ctx.db,
        `تنبيه نقص مخزون: ${updated.name}`,
        `تم صرف ${Math.abs(Math.round(delta))}، المتبقي ${newQty} ${updated.unit_label} (الحد الأدنى ${updated.min_quantity}).`,
        'info',
        id
      );
    }
    sendJson(ctx.res, 200, {
      item: { ...updated, is_low_stock: isLow },
      suggest_purchase: isLow,
      message: isLow ? 'تم التحديث — الصنف وصل للحد الأدنى ويُنصح بطلب شراء' : 'تم تحديث رصيد المخزون',
    });
  });

  // 5) Accountant & Manager CSV/Excel Exports (UTF-8 BOM)
  router.get('/api/reports/export', requireAuth, requireRoles('admin', 'supervisor'), (ctx) => {
    const type = String(ctx.query.type || 'attendance').toLowerCase();
    const dateStamp = nowIso().slice(0, 10);

    if (type === 'attendance') {
      const rows = ctx.db.prepare(`
        SELECT a.work_date, e.employee_code, e.full_name, a.status, a.check_in, a.check_out, a.outside_reason AS note
        FROM attendance a
        LEFT JOIN employees e ON e.id = a.employee_id
        ORDER BY a.work_date DESC, e.id ASC
        LIMIT 500
      `).all();
      return sendCsv(
        ctx.res,
        `masar-attendance-${dateStamp}.csv`,
        ['التاريخ', 'كود الموظف', 'الاسم', 'الحالة', 'الحضور', 'الانصراف', 'ملاحظة'],
        rows.map((r) => [r.work_date, r.employee_code, r.full_name, r.status, r.check_in || '', r.check_out || '', r.note || ''])
      );
    }

    if (type === 'penalties') {
      const rows = ctx.db.prepare(`
        SELECT p.created_at, e.full_name, p.reason_label, p.points_deducted, p.repeat_count, p.note
        FROM point_penalties p
        LEFT JOIN employees e ON e.id = p.employee_id
        ORDER BY p.created_at DESC
        LIMIT 500
      `).all();
      return sendCsv(
        ctx.res,
        `masar-penalties-${dateStamp}.csv`,
        ['التاريخ', 'الموظف', 'السبب', 'النقاط المخصومة', 'رقم التكرار', 'ملاحظة'],
        rows.map((r) => [r.created_at, r.full_name, r.reason_label, r.points_deducted, r.repeat_count, r.note || ''])
      );
    }

    if (type === 'tasks') {
      const rows = ctx.db.prepare(`
        SELECT t.ticket_number, t.title, t.requester_name, t.status, t.priority, e.full_name AS assignee_name,
               t.expected_minutes, t.client_rating, t.created_at
        FROM tickets t
        LEFT JOIN employees e ON e.id = t.assignee_id
        ORDER BY t.created_at DESC
        LIMIT 500
      `).all();
      return sendCsv(
        ctx.res,
        `masar-tasks-${dateStamp}.csv`,
        ['رقم المهمة', 'العنوان', 'العميل', 'الحالة', 'الأولوية', 'الفني', 'الوقت المتوقع (دقيقة)', 'تقييم العميل', 'تاريخ الإنشاء'],
        rows.map((r) => [r.ticket_number, r.title, r.requester_name, r.status, r.priority, r.assignee_name || '', r.expected_minutes || 60, r.client_rating || '', r.created_at])
      );
    }

    if (type === 'points') {
      const month = String(ctx.query.value || nowIso().slice(0, 7));
      const emps = ctx.db.prepare("SELECT id, employee_code, full_name, job_title FROM employees WHERE role != 'client'").all();
      const rows = emps.map((emp) => {
        const done = ctx.db.prepare("SELECT COUNT(*) AS cnt, COALESCE(SUM(CASE WHEN client_rating = 5 THEN 5 WHEN client_rating = 4 THEN 3 WHEN client_rating = 3 THEN 1 WHEN client_rating IN (1,2) THEN -2 ELSE 0 END), 0) AS rating_pts FROM tickets WHERE assignee_id = ? AND status IN ('resolved','closed') AND COALESCE(resolved_at, updated_at) LIKE ?").get(emp.id, `${month}%`);
        const att = ctx.db.prepare("SELECT SUM(CASE WHEN status='present' THEN 1 ELSE 0 END) AS p, SUM(CASE WHEN status='late' THEN 1 ELSE 0 END) AS l FROM attendance WHERE employee_id = ? AND work_date LIKE ?").get(emp.id, `${month}%`);
        const pen = ctx.db.prepare('SELECT COALESCE(SUM(points_deducted), 0) AS total FROM point_penalties WHERE employee_id = ? AND created_at LIKE ?').get(emp.id, `${month}%`);
        const taskPts = Number(done?.cnt || 0) * 10;
        const ratingPts = Number(done?.rating_pts || 0);
        const attPts = Number(att?.p || 0) * 2 - Number(att?.l || 0) * 2;
        const penPts = Number(pen?.total || 0);
        return [month, emp.employee_code, emp.full_name, emp.job_title, done?.cnt || 0, taskPts, ratingPts, attPts, penPts, taskPts + ratingPts + attPts - penPts];
      });
      return sendCsv(
        ctx.res,
        `masar-points-${month}.csv`,
        ['الشهر', 'كود الموظف', 'الاسم', 'الوظيفة', 'المهام المنجزة', 'نقاط المهام', 'نقاط تقييم العملاء', 'نقاط الحضور', 'الخصومات', 'الإجمالي'],
        rows
      );
    }

    throw new HttpError(400, 'نوع التقرير غير مدعوم. استخدم attendance أو points أو penalties أو tasks');
  });

  // 6) Automated Daily SQLite Backup Endpoints
  router.post('/api/admin/backup', requireAuth, requireRoles('admin'), (ctx) => {
    const dbFile = resolveCurrentDbPath(ctx.db);
    if (!dbFile || !fs.existsSync(dbFile)) {
      return sendJson(ctx.res, 200, {
        backed_up: false,
        in_memory: true,
        message: 'قاعدة البيانات تعمل في الذاكرة (in-memory) ولا يوجد ملف على القرص للنسخ الاحتياطي',
      });
    }
    const backupDir = getBackupDir();
    fs.mkdirSync(backupDir, { recursive: true });
    const stamp = nowIso().replace(/[:.]/g, '-');
    const filename = `masar-backup-${stamp}.db`;
    const dest = path.join(backupDir, filename);
    fs.copyFileSync(dbFile, dest);
    const stat = fs.statSync(dest);
    sendJson(ctx.res, 201, {
      backed_up: true,
      filename,
      size_bytes: stat.size,
      created_at: nowIso(),
    });
  });

  router.get('/api/admin/backups', requireAuth, requireRoles('admin'), (ctx) => {
    const backupDir = getBackupDir();
    if (!fs.existsSync(backupDir)) {
      return sendJson(ctx.res, 200, { backups: [] });
    }
    const backups = fs
      .readdirSync(backupDir)
      .filter((f) => f.endsWith('.db'))
      .map((f) => {
        const st = fs.statSync(path.join(backupDir, f));
        return { filename: f, size_bytes: st.size, created_at: st.mtime.toISOString() };
      })
      .sort((a, b) => b.created_at.localeCompare(a.created_at));
    sendJson(ctx.res, 200, { backups });
  });

  // 7) Built-in Arabic RTL Web Dashboard
  router.get('/dashboard', (ctx) => {
    const lic = getLicenseStatus(ctx.db);
    const employeesCount = ctx.db.prepare("SELECT COUNT(*) AS cnt FROM employees WHERE role != 'client'").get().cnt;
    const clientsCount = ctx.db.prepare('SELECT COUNT(*) AS cnt FROM clients').get().cnt;
    const openTickets = ctx.db.prepare("SELECT COUNT(*) AS cnt FROM tickets WHERE status IN ('open', 'in_progress', 'waiting')").get().cnt;
    const doneTickets = ctx.db.prepare("SELECT COUNT(*) AS cnt FROM tickets WHERE status IN ('resolved', 'closed')").get().cnt;
    const lowStock = ctx.db.prepare('SELECT name, sku, quantity, min_quantity, unit_label FROM inventory_items WHERE quantity <= min_quantity ORDER BY quantity ASC').all();
    const recentTickets = ctx.db.prepare(`
      SELECT t.id, t.ticket_number, t.title, t.requester_name, t.status, t.client_rating, e.full_name AS assignee_name
      FROM tickets t
      LEFT JOIN employees e ON e.id = t.assignee_id
      ORDER BY t.id DESC
      LIMIT 8
    `).all();

    const lowRows = lowStock.length
      ? lowStock.map((i) => `<li><strong>${escapeHtml(i.name)}</strong> (${escapeHtml(i.sku)}) — المتبقي: <span class="badge warn">${i.quantity} ${escapeHtml(i.unit_label)}</span></li>`).join('')
      : '<li class="ok">جميع أصناف المخزون فوق الحد الأدنى.</li>';

    const ticketRows = recentTickets
      .map(
        (t) => `<tr>
          <td>${escapeHtml(t.ticket_number)}</td>
          <td>${escapeHtml(t.title)}</td>
          <td>${escapeHtml(t.requester_name)}</td>
          <td>${escapeHtml(t.assignee_name || 'غير معين')}</td>
          <td>${escapeHtml(t.status)}</td>
          <td>${t.client_rating ? `${t.client_rating} ★` : '—'}</td>
          <td><a href="/api/tickets/${t.id}/report-html" target="_blank">تقرير PDF</a></td>
        </tr>`
      )
      .join('');

    const html = `<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>لوحة تحكم مسار — ${escapeHtml(lic.company_name || 'Masar')}</title>
  <style>
    body { font-family: system-ui, -apple-system, "Segoe UI", Tahoma, sans-serif; background: #f1f5f9; color: #0f172a; margin: 0; padding: 24px; }
    .wrap { max-width: 1120px; margin: 0 auto; }
    .top { display: flex; justify-content: space-between; align-items: center; background: #0f766e; color: #fff; padding: 18px 22px; border-radius: 16px; margin-bottom: 18px; }
    .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(200px, 1fr)); gap: 12px; margin-bottom: 18px; }
    .kpi { background: #fff; border-radius: 14px; padding: 16px; box-shadow: 0 4px 12px rgba(15,23,42,.05); }
    .kpi .num { font-size: 28px; font-weight: 800; color: #0f766e; }
    .kpi .lbl { font-size: 13px; color: #475569; margin-top: 4px; }
    .card { background: #fff; border-radius: 14px; padding: 18px; box-shadow: 0 4px 12px rgba(15,23,42,.05); margin-bottom: 16px; }
    h2 { margin: 0 0 12px; font-size: 16px; color: #0f766e; }
    table { width: 100%; border-collapse: collapse; font-size: 13px; }
    th, td { border-bottom: 1px solid #e2e8f0; padding: 10px 8px; text-align: right; }
    .badge { display: inline-block; padding: 3px 10px; border-radius: 999px; font-size: 12px; font-weight: 700; }
    .badge.ok { background: #dcfce7; color: #166534; }
    .badge.warn { background: #fef3c7; color: #92400e; }
    a { color: #0f766e; font-weight: 700; text-decoration: none; }
    .links { display: flex; flex-wrap: wrap; gap: 10px; }
    .btn { background: #ecfdf5; border: 1px solid #a7f3d0; padding: 8px 12px; border-radius: 10px; font-size: 13px; }
  </style>
</head>
<body>
  <div class="wrap">
    <div class="top">
      <div>
        <div style="font-size:20px;font-weight:800;">لوحة تحكم مسار — ${escapeHtml(lic.company_name || 'إدارة الصيانة والفرق الميدانية')}</div>
        <div style="font-size:12px;opacity:.9;">الإصدار 2.17.0 • حالة الترخيص: ${lic.valid ? 'مفعّل' : 'غير مفعّل / قراءة فقط'}</div>
      </div>
      <div class="badge ${lic.valid ? 'ok' : 'warn'}">${lic.valid ? 'نشط' : 'انتبه'}</div>
    </div>

    <div class="grid">
      <div class="kpi"><div class="num">${employeesCount}</div><div class="lbl">الموظفون والفنيون</div></div>
      <div class="kpi"><div class="num">${clientsCount}</div><div class="lbl">العملاء المتعاقدون</div></div>
      <div class="kpi"><div class="num">${openTickets}</div><div class="lbl">المهام المفتوحة والجارية</div></div>
      <div class="kpi"><div class="num">${doneTickets}</div><div class="lbl">المهام المكتملة</div></div>
    </div>

    <div class="card">
      <h2>تنبيهات المخزون وقطع الغيار (${lowStock.length})</h2>
      <ul style="margin:0;padding-right:18px;line-height:1.9;">${lowRows}</ul>
    </div>

    <div class="card">
      <h2>أحدث المهام والتقارير الرسمية</h2>
      <table>
        <thead><tr><th>الرقم</th><th>العنوان</th><th>العميل</th><th>الفني</th><th>الحالة</th><th>التقييم</th><th>التقرير</th></tr></thead>
        <tbody>${ticketRows}</tbody>
      </table>
    </div>

    <div class="card">
      <h2>روابط التصدير السريع للمحاسبة والإدارة (CSV / Excel)</h2>
      <div class="links">
        <span class="btn"><code>/api/reports/export?type=attendance</code> — الحضور والانصراف</span>
        <span class="btn"><code>/api/reports/export?type=points</code> — النقاط والتقييم</span>
        <span class="btn"><code>/api/reports/export?type=penalties</code> — الجزاءات</span>
        <span class="btn"><code>/api/reports/export?type=tasks</code> — المهام والتقييمات</span>
      </div>
    </div>
  </div>
</body>
</html>`;
    sendHtml(ctx.res, 200, html);
  });
}
