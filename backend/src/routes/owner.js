import fs from 'node:fs';
import path from 'node:path';
import { requireAuth, requireOwner, sanitizeEmployee } from '../middleware/auth.js';
import { seedDatabase } from '../db/seed.js';
import { hashPassword, signJwt, verifyPassword } from '../utils/crypto.js';
import { HttpError, nowIso, readJsonBody, sendJson } from '../utils/http.js';
import { getServerId, verifyOwnerActionCode } from '../utils/license.js';

function getDbFilePath() {
  return process.env.DB_PATH || path.join(process.cwd(), 'data', 'masar.db');
}

function getBackupDir() {
  return path.join(path.dirname(getDbFilePath()), 'backups');
}

function createBackupFile(db, prefix = 'masar-backup') {
  const dbPath = getDbFilePath();
  if (!dbPath || dbPath === ':memory:' || !fs.existsSync(dbPath)) {
    return null;
  }
  try {
    db.exec('PRAGMA wal_checkpoint(TRUNCATE);');
  } catch {
    // ignore if journal mode is not WAL
  }
  const backupDir = getBackupDir();
  fs.mkdirSync(backupDir, { recursive: true });
  const stamp = new Date().toISOString().replace(/[:.]/g, '-');
  const filename = `${prefix}-${stamp}.db`;
  const dest = path.join(backupDir, filename);
  fs.copyFileSync(dbPath, dest);
  const st = fs.statSync(dest);
  return { filename, size_bytes: st.size, created_at: st.mtime.toISOString(), path: dest };
}

function wipeOperationalTables(db, keepEmployeeId) {
  const tablesToClear = [
    'task_spare_parts',
    'task_media',
    'nearby_alert_logs',
    'ticket_notes',
    'task_reports',
    'task_location_logs',
    'task_rejections',
    'ticket_subtasks',
    'task_visits',
    'monitor_reports',
    'tickets',
    'client_contacts',
    'client_branches',
    'clients',
    'internal_requests',
    'leave_requests',
    'schedule_requests',
    'schedule_plans',
    'attendance',
    'point_penalties',
    'notifications',
    'registration_requests',
    'password_reset_requests',
    'device_tokens',
    'inventory_items',
    'geofence_zones',
    'departments',
    'shifts',
  ];

  db.exec('PRAGMA foreign_keys = OFF;');
  try {
    for (const t of tablesToClear) {
      try {
        db.exec(`DELETE FROM ${t};`);
      } catch {
        // table may not exist in older schemas
      }
    }
    if (keepEmployeeId) {
      db.prepare('DELETE FROM employees WHERE id != ?').run(keepEmployeeId);
      db.prepare('UPDATE employees SET department_id = NULL, shift_id = NULL, is_owner = 1, role = ? WHERE id = ?').run(
        'admin',
        keepEmployeeId,
      );
    } else {
      db.exec('DELETE FROM employees;');
    }
  } finally {
    db.exec('PRAGMA foreign_keys = ON;');
  }
}

function countTable(db, table) {
  try {
    return Number(db.prepare(`SELECT COUNT(*) AS cnt FROM ${table}`).get()?.cnt || 0);
  } catch {
    return 0;
  }
}

export function ensurePrimaryOwner(db) {
  const ownerEmail = (process.env.OWNER_EMAIL || '').trim().toLowerCase();
  if (ownerEmail) {
    const target = db.prepare('SELECT id FROM employees WHERE LOWER(email) = ? LIMIT 1').get(ownerEmail);
    if (target) {
      db.prepare('UPDATE employees SET is_owner = CASE WHEN id = ? THEN 1 ELSE 0 END').run(target.id);
      return;
    }
  }
  const hasOwner = db.prepare('SELECT id FROM employees WHERE is_owner = 1 LIMIT 1').get();
  if (hasOwner) return;
  const firstAdmin = db.prepare("SELECT id FROM employees WHERE role = 'admin' ORDER BY id ASC LIMIT 1").get();
  if (firstAdmin) {
    db.prepare('UPDATE employees SET is_owner = 1 WHERE id = ?').run(firstAdmin.id);
  }
}

export function registerOwnerRoutes(router) {
  // Any authenticated user can update their own email and/or password (requires current_password)
  router.put('/api/auth/me/credentials', requireAuth, async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const currentPassword = String(body.current_password || '');
    const newEmail = body.email !== undefined ? String(body.email).trim().toLowerCase() : '';
    const newPassword = body.new_password !== undefined ? String(body.new_password) : '';

    if (!currentPassword) {
      throw new HttpError(400, 'يجب إدخال كلمة المرور الحالية لتأكيد الهوية');
    }
    if (!newEmail && !newPassword) {
      throw new HttpError(400, 'أدخل البريد الإلكتروني الجديد أو كلمة المرور الجديدة');
    }

    const row = ctx.db.prepare('SELECT * FROM employees WHERE id = ?').get(ctx.user.id);
    if (!row || !verifyPassword(currentPassword, row.password_hash)) {
      throw new HttpError(401, 'كلمة المرور الحالية غير صحيحة');
    }

    if (newEmail && newEmail !== row.email.toLowerCase()) {
      if (!newEmail.includes('@') || !newEmail.includes('.')) {
        throw new HttpError(400, 'صيغة البريد الإلكتروني غير صحيحة');
      }
      const dup = ctx.db
        .prepare('SELECT id FROM employees WHERE LOWER(email) = ? AND id != ?')
        .get(newEmail, ctx.user.id);
      if (dup) {
        throw new HttpError(409, 'هذا البريد الإلكتروني مستخدم لحساب آخر بالفعل');
      }
    }

    if (newPassword && newPassword.length < 6) {
      throw new HttpError(400, 'كلمة المرور الجديدة يجب أن تكون 6 أحرف على الأقل');
    }

    const finalEmail = newEmail || row.email;
    const finalHash = newPassword ? hashPassword(newPassword) : row.password_hash;

    ctx.db
      .prepare('UPDATE employees SET email = ?, password_hash = ? WHERE id = ?')
      .run(finalEmail, finalHash, ctx.user.id);

    const updated = ctx.db
      .prepare(`
        SELECT e.*, d.name AS department_name, d.settings_json AS department_settings_json,
               s.name AS shift_name,
               s.start_time AS shift_start_time, s.end_time AS shift_end_time,
               s.grace_minutes AS shift_grace_minutes
        FROM employees e
        LEFT JOIN departments d ON d.id = e.department_id
        LEFT JOIN shifts s ON s.id = e.shift_id
        WHERE e.id = ?
      `)
      .get(ctx.user.id);

    const safeUser = sanitizeEmployee(updated);
    const token = signJwt({ sub: safeUser.id, role: safeUser.role, email: safeUser.email });
    sendJson(ctx.res, 200, {
      message: 'تم تحديث بيانات الدخول بنجاح',
      token,
      user: safeUser,
    });
  });

  // Exclusive Owner status & DB table counts
  router.get('/api/owner/status', requireAuth, requireOwner, (ctx) => {
    const backupDir = getBackupDir();
    let backups = [];
    if (fs.existsSync(backupDir)) {
      backups = fs
        .readdirSync(backupDir)
        .filter((f) => f.endsWith('.db'))
        .map((f) => {
          const st = fs.statSync(path.join(backupDir, f));
          return { filename: f, size_bytes: st.size, created_at: st.mtime.toISOString() };
        })
        .sort((a, b) => b.created_at.localeCompare(a.created_at));
    }

    sendJson(ctx.res, 200, {
      server_id: getServerId(ctx.db),
      counts: {
        employees: countTable(ctx.db, 'employees'),
        tickets: countTable(ctx.db, 'tickets'),
        clients: countTable(ctx.db, 'clients'),
        attendance: countTable(ctx.db, 'attendance'),
        internal_requests: countTable(ctx.db, 'internal_requests'),
        inventory_items: countTable(ctx.db, 'inventory_items'),
        departments: countTable(ctx.db, 'departments'),
      },
      backups,
    });
  });

  // Owner backup create
  router.post('/api/owner/backup', requireAuth, requireOwner, (ctx) => {
    const backup = createBackupFile(ctx.db, 'owner-backup');
    if (!backup) {
      throw new HttpError(400, 'لا يمكن إنشاء نسخة احتياطية في وضع الذاكرة المؤقتة');
    }
    sendJson(ctx.res, 201, {
      message: `تم إنشاء نسخة احتياطية بنجاح (${backup.filename})`,
      backup: {
        filename: backup.filename,
        size_bytes: backup.size_bytes,
        created_at: backup.created_at,
      },
    });
  });

  // Owner backup list
  router.get('/api/owner/backups', requireAuth, requireOwner, (ctx) => {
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

  // Owner backup download
  router.get('/api/owner/backups/:filename/download', requireAuth, requireOwner, (ctx) => {
    const safeName = path.basename(String(ctx.params.filename || ''));
    if (!safeName.endsWith('.db') || safeName !== ctx.params.filename) {
      throw new HttpError(400, 'اسم ملف النسخة الاحتياطية غير صالح');
    }
    const fullPath = path.join(getBackupDir(), safeName);
    if (!fs.existsSync(fullPath)) {
      throw new HttpError(404, 'ملف النسخة الاحتياطية غير موجود');
    }
    const data = fs.readFileSync(fullPath);
    ctx.res.writeHead(200, {
      'Content-Type': 'application/octet-stream',
      'Content-Disposition': `attachment; filename="${safeName}"`,
      'Content-Length': data.length,
    });
    ctx.res.end(data);
  });

  // Owner restore backup (requires Ed25519 approval code for 'restore_backup')
  router.post('/api/owner/backups/restore', requireAuth, requireOwner, async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const serverId = getServerId(ctx.db);
    const check = verifyOwnerActionCode(ctx.db, body.owner_code, 'restore_backup', serverId);
    if (!check.valid) {
      throw new HttpError(403, check.reason);
    }

    const safeName = path.basename(String(body.filename || ''));
    if (!safeName.endsWith('.db')) {
      throw new HttpError(400, 'اسم ملف النسخة الاحتياطية غير صالح');
    }
    const sourcePath = path.join(getBackupDir(), safeName);
    if (!fs.existsSync(sourcePath)) {
      throw new HttpError(404, 'ملف النسخة الاحتياطية غير موجود');
    }

    const preBackup = createBackupFile(ctx.db, 'pre-restore');
    const dbPath = getDbFilePath();
    if (dbPath && dbPath !== ':memory:') {
      fs.copyFileSync(sourcePath, dbPath);
    }
    sendJson(ctx.res, 200, {
      message: `تمت استعادة النسخة (${safeName}) بنجاح. يُنصح بإعادة تشغيل الخادم لتحديث الاتصال.`,
      pre_restore_backup: preBackup?.filename || null,
      restored_file: safeName,
    });
  });

  // Owner wipe / reset database (requires Ed25519 approval code for 'wipe')
  router.post('/api/owner/wipe', requireAuth, requireOwner, async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const serverId = getServerId(ctx.db);
    const check = verifyOwnerActionCode(ctx.db, body.owner_code, 'wipe', serverId);
    if (!check.valid) {
      throw new HttpError(403, check.reason);
    }

    const preBackup = createBackupFile(ctx.db, 'pre-wipe');
    wipeOperationalTables(ctx.db, ctx.user.id);

    sendJson(ctx.res, 200, {
      message: 'تم تفريغ جميع البيانات بنجاح مع أخذ نسخة احتياطية إلزامية، وإبقاء حساب المالك فقط.',
      pre_wipe_backup: preBackup?.filename || null,
      counts: {
        employees: countTable(ctx.db, 'employees'),
        tickets: countTable(ctx.db, 'tickets'),
        clients: countTable(ctx.db, 'clients'),
      },
    });
  });

  // Owner init new clean company or seed demo data (requires Ed25519 approval code)
  router.post('/api/owner/init-data', requireAuth, requireOwner, async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const mode = body.mode === 'demo' ? 'demo' : 'clean';
    const expectedAction = mode === 'demo' ? 'seed_demo' : 'init_clean';
    const serverId = getServerId(ctx.db);
    const check = verifyOwnerActionCode(ctx.db, body.owner_code, expectedAction, serverId);
    if (!check.valid) {
      throw new HttpError(403, check.reason);
    }

    const preBackup = createBackupFile(ctx.db, `pre-init-${mode}`);

    if (mode === 'clean') {
      wipeOperationalTables(ctx.db, ctx.user.id);
      const newEmail = body.admin_email ? String(body.admin_email).trim().toLowerCase() : '';
      const newPassword = body.admin_password ? String(body.admin_password) : '';
      const newName = body.admin_name ? String(body.admin_name).trim() : '';
      if (newEmail && (!newEmail.includes('@') || !newEmail.includes('.'))) {
        throw new HttpError(400, 'صيغة البريد الإلكتروني غير صحيحة');
      }
      if (newPassword && newPassword.length < 6) {
        throw new HttpError(400, 'كلمة المرور يجب أن تكون 6 أحرف على الأقل');
      }
      if (newEmail) ctx.db.prepare('UPDATE employees SET email = ? WHERE id = ?').run(newEmail, ctx.user.id);
      if (newPassword) {
        ctx.db.prepare('UPDATE employees SET password_hash = ? WHERE id = ?').run(hashPassword(newPassword), ctx.user.id);
      }
      if (newName) ctx.db.prepare('UPDATE employees SET full_name = ? WHERE id = ?').run(newName, ctx.user.id);

      const updated = ctx.db.prepare('SELECT * FROM employees WHERE id = ?').get(ctx.user.id);
      const safeUser = sanitizeEmployee(updated);
      const token = signJwt({ sub: safeUser.id, role: safeUser.role, email: safeUser.email });
      return sendJson(ctx.res, 200, {
        message: 'تمت تهيئة قاعدة بيانات شركة جديدة فارغة بنجاح.',
        mode: 'clean',
        pre_init_backup: preBackup?.filename || null,
        token,
        user: safeUser,
      });
    }

    // Demo mode seed
    wipeOperationalTables(ctx.db, null);
    seedDatabase(ctx.db);
    ensurePrimaryOwner(ctx.db);
    const ownerRow = ctx.db.prepare('SELECT * FROM employees WHERE is_owner = 1 LIMIT 1').get();
    const safeUser = sanitizeEmployee(ownerRow);
    const token = safeUser ? signJwt({ sub: safeUser.id, role: safeUser.role, email: safeUser.email }) : null;
    sendJson(ctx.res, 200, {
      message: 'تم توليد بيانات تجريبية جديدة للاختبار بنجاح.',
      mode: 'demo',
      pre_init_backup: preBackup?.filename || null,
      token,
      user: safeUser,
    });
  });

  // v2.26.0: Emergency Owner Password Recovery (Ed25519 one-time code, no login/server access required)
  router.post('/api/auth/owner-recover', async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const serverId = getServerId(ctx.db);
    const check = verifyOwnerActionCode(ctx.db, body.owner_code, 'reset_owner_password', serverId);
    if (!check.valid) {
      throw new HttpError(403, check.reason);
    }

    const newPassword = String(body.new_password || '');
    const newEmail = body.new_email !== undefined ? String(body.new_email).trim().toLowerCase() : '';
    if (newPassword.length < 6) {
      throw new HttpError(400, 'كلمة المرور الجديدة يجب أن تكون 6 أحرف على الأقل');
    }
    if (newEmail && (!newEmail.includes('@') || !newEmail.includes('.'))) {
      throw new HttpError(400, 'صيغة البريد الإلكتروني الجديد غير صحيحة');
    }

    ensurePrimaryOwner(ctx.db);
    const owner = ctx.db.prepare('SELECT * FROM employees WHERE is_owner = 1 LIMIT 1').get();
    if (!owner) {
      throw new HttpError(404, 'لا يوجد حساب مالك معرّف في قاعدة البيانات');
    }

    const finalEmail = newEmail || owner.email;
    if (newEmail && newEmail !== owner.email.toLowerCase()) {
      const dup = ctx.db
        .prepare('SELECT id FROM employees WHERE LOWER(email) = ? AND id != ?')
        .get(newEmail, owner.id);
      if (dup) {
        throw new HttpError(409, 'هذا البريد الإلكتروني مستخدم لحساب آخر بالفعل');
      }
    }

    ctx.db
      .prepare('UPDATE employees SET email = ?, password_hash = ?, status = ? WHERE id = ?')
      .run(finalEmail, hashPassword(newPassword), 'active', owner.id);

    const updated = ctx.db.prepare('SELECT * FROM employees WHERE id = ?').get(owner.id);
    const safeUser = sanitizeEmployee(updated);
    const token = signJwt({ sub: safeUser.id, role: safeUser.role, email: safeUser.email });
    sendJson(ctx.res, 200, {
      message: 'تمت استعادة حساب المالك وتحديث كلمة المرور بنجاح.',
      token,
      user: safeUser,
    });
  });

  // v2.26.0: Regular user forgot-password request (notifies admins/owner, no SMTP needed)
  router.post('/api/auth/forgot-password', async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const email = String(body.email || '').trim().toLowerCase();
    const note = String(body.note || '').trim().slice(0, 300);
    if (!email || !email.includes('@')) {
      throw new HttpError(400, 'يرجى إدخال بريد إلكتروني صحيح');
    }

    const emp = ctx.db.prepare('SELECT id, full_name, email FROM employees WHERE LOWER(email) = ?').get(email);
    if (emp) {
      const existing = ctx.db
        .prepare("SELECT id FROM password_reset_requests WHERE employee_id = ? AND status = 'pending' LIMIT 1")
        .get(emp.id);
      if (!existing) {
        const ts = nowIso();
        ctx.db.prepare(`
          INSERT INTO password_reset_requests (employee_id, email, full_name, note, status, created_at)
          VALUES (?, ?, ?, ?, 'pending', ?)
        `).run(emp.id, emp.email, emp.full_name, note, ts);

        const admins = ctx.db.prepare("SELECT id FROM employees WHERE role = 'admin' OR is_owner = 1").all();
        const insertNotif = ctx.db.prepare(`
          INSERT INTO notifications (employee_id, title, body, kind, is_read, created_at)
          VALUES (?, ?, ?, 'info', 0, ?)
        `);
        for (const a of admins) {
          insertNotif.run(
            a.id,
            'طلب استعادة كلمة مرور',
            `المستخدم ${emp.full_name} (${emp.email}) يطلب إعادة تعيين كلمة المرور.${note ? ` ملاحظة: ${note}` : ''}`,
            ts,
          );
        }
      }
    }

    sendJson(ctx.res, 200, {
      message: 'إذا كان البريد مسجلاً لدينا فقد تم إرسال طلب استعادة كلمة المرور للإدارة للموافقة عليه.',
    });
  });

  // v2.26.0: Admin list password reset requests
  router.get('/api/admin/password-reset-requests', requireAuth, (ctx) => {
    if (ctx.user.role !== 'admin' && !ctx.user.is_owner) {
      throw new HttpError(403, 'هذا القسم مخصص للمدير أو المالك فقط');
    }
    const rows = ctx.db.prepare(`
      SELECT r.*, e.role AS employee_role, e.job_title,
             rv.full_name AS reviewer_name
      FROM password_reset_requests r
      JOIN employees e ON e.id = r.employee_id
      LEFT JOIN employees rv ON rv.id = r.reviewed_by
      ORDER BY CASE r.status WHEN 'pending' THEN 0 ELSE 1 END, r.id DESC
      LIMIT 100
    `).all();
    sendJson(ctx.res, 200, { requests: rows });
  });

  // v2.26.0: Admin resolve (approve with new_password / reject) password reset request
  router.post('/api/admin/password-reset-requests/:id/resolve', requireAuth, async (ctx) => {
    if (ctx.user.role !== 'admin' && !ctx.user.is_owner) {
      throw new HttpError(403, 'هذا الإجراء مخصص للمدير أو المالك فقط');
    }
    const reqId = Number(ctx.params.id);
    const body = await readJsonBody(ctx.req);
    const action = body.action === 'approve' ? 'approve' : 'reject';
    const reviewNote = String(body.review_note || '').trim();

    const row = ctx.db.prepare('SELECT * FROM password_reset_requests WHERE id = ?').get(reqId);
    if (!row) {
      throw new HttpError(404, 'طلب الاستعادة غير موجود');
    }
    if (row.status !== 'pending') {
      throw new HttpError(400, 'تمت معالجة هذا الطلب مسبقاً');
    }

    const target = ctx.db.prepare('SELECT id, is_owner FROM employees WHERE id = ?').get(row.employee_id);
    if (target?.is_owner && !ctx.user.is_owner) {
      throw new HttpError(403, 'لا يمكن لمدير آخر تغيير كلمة مرور المالك');
    }

    const ts = nowIso();
    if (action === 'approve') {
      const newPassword = String(body.new_password || '');
      if (newPassword.length < 6) {
        throw new HttpError(400, 'أدخل كلمة مرور جديدة من 6 أحرف على الأقل');
      }
      ctx.db.prepare('UPDATE employees SET password_hash = ? WHERE id = ?').run(hashPassword(newPassword), row.employee_id);
      ctx.db.prepare(`
        UPDATE password_reset_requests
        SET status = 'approved', reviewed_by = ?, review_note = ?, reviewed_at = ?
        WHERE id = ?
      `).run(ctx.user.id, reviewNote, ts, reqId);
      ctx.db.prepare(`
        INSERT INTO notifications (employee_id, title, body, kind, is_read, created_at)
        VALUES (?, 'تمت إعادة تعيين كلمة المرور', ?, 'info', 0, ?)
      `).run(row.employee_id, 'وافقت الإدارة على طلبك. تواصل مع المدير لاستلام كلمة المرور المؤقتة.', ts);
      return sendJson(ctx.res, 200, { message: 'تم تعيين كلمة المرور الجديدة بنجاح', status: 'approved' });
    }

    ctx.db.prepare(`
      UPDATE password_reset_requests
      SET status = 'rejected', reviewed_by = ?, review_note = ?, reviewed_at = ?
      WHERE id = ?
    `).run(ctx.user.id, reviewNote, ts, reqId);
    sendJson(ctx.res, 200, { message: 'تم رفض طلب الاستعادة', status: 'rejected' });
  });
}
