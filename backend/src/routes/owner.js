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
    'task_reports',
    'task_subtasks',
    'task_visits',
    'ticket_events',
    'ticket_locations',
    'tickets',
    'client_media',
    'clients',
    'internal_requests',
    'leave_requests',
    'schedule_entries',
    'attendance',
    'point_events',
    'penalties',
    'monitor_reports',
    'notifications',
    'registration_requests',
    'device_tokens',
    'inventory_items',
    'work_zones',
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
}
