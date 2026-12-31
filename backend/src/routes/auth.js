import { createNotification } from '../db/database.js';
import { requireAuth, requirePermission, requireRoles, sanitizeEmployee } from '../middleware/auth.js';
import { hashPassword, signJwt, verifyPassword } from '../utils/crypto.js';
import { HttpError, nowIso, readJsonBody, requireFields, sendJson } from '../utils/http.js';
import { ALL_PERMISSION_KEYS, defaultPermissionsForRole } from '../utils/permissions.js';
import { getLicenseStatus, verifyAccountCode } from '../utils/license.js';

const REG_AVATAR_COLORS = ['#0F766E', '#0369A1', '#7C3AED', '#BE185D', '#B45309', '#047857', '#1D4ED8'];

export function registerAuthRoutes(router) {
  router.get('/api/auth/departments-public', (ctx) => {
    const departments = ctx.db.prepare('SELECT id, name FROM departments ORDER BY id ASC').all();
    sendJson(ctx.res, 200, { departments });
  });

  router.post('/api/auth/register-request', async (ctx) => {
    const body = await readJsonBody(ctx.req);
    requireFields(body, ['full_name', 'email', 'password']);

    const fullName = String(body.full_name).trim();
    const email = String(body.email).trim().toLowerCase();
    const password = String(body.password);
    if (password.length < 6) {
      throw new HttpError(400, 'يجب أن تتكون كلمة المرور من 6 أحرف على الأقل');
    }

    const existsEmp = ctx.db.prepare('SELECT id FROM employees WHERE LOWER(email) = ?').get(email);
    if (existsEmp) {
      throw new HttpError(409, 'هذا البريد الإلكتروني مسجل مسبقاً في النظام');
    }
    const existsReq = ctx.db
      .prepare("SELECT id FROM registration_requests WHERE LOWER(email) = ? AND status = 'pending'")
      .get(email);
    if (existsReq) {
      throw new HttpError(409, 'يوجد طلب تسجيل معلق بنفس البريد الإلكتروني بانتظار موافقة الإدارة');
    }

    const now = nowIso();
    const accountType = body.account_type === 'client' ? 'client' : 'employee';
    const companyName = String(body.company_name || '').trim();
    const businessType = String(body.business_type || '').trim();
    const branches = Array.isArray(body.branches) ? body.branches : [];
    const contacts = Array.isArray(body.contacts) ? body.contacts : [];
    const branchCount = Math.max(branches.length, Number(body.branch_count || 0));

    const info = ctx.db
      .prepare(`
        INSERT INTO registration_requests
          (full_name, email, phone, password_hash, job_title, requested_department_id,
           account_type, company_name, business_type, branch_count, branches_json, contacts_json, note, status, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'pending', ?)
      `)
      .run(
        fullName,
        email,
        String(body.phone || '').trim(),
        hashPassword(password),
        String(body.job_title || (accountType === 'client' ? 'ممثل عميل' : '')).trim(),
        body.requested_department_id ? Number(body.requested_department_id) : null,
        accountType,
        companyName,
        businessType,
        branchCount,
        JSON.stringify(branches),
        JSON.stringify(contacts),
        String(body.note || '').trim(),
        now
      );

    const newId = Number(info.lastInsertRowid);
    const candidates = ctx.db.prepare("SELECT id, is_owner, permissions_json FROM employees WHERE status != 'inactive'").all();
    for (const a of candidates) {
      let allowed = Boolean(a.is_owner);
      if (!allowed && a.permissions_json) {
        try {
          const p = JSON.parse(a.permissions_json);
          allowed = p.approve_registrations === true;
        } catch {
          allowed = false;
        }
      }
      if (!allowed) continue;
      createNotification(ctx.db, {
        employeeId: a.id,
        title: accountType === 'client'
          ? 'طلب تسجيل عميل جديد بانتظار موافقتك'
          : 'طلب تسجيل حساب جديد بانتظار موافقتك',
        body: accountType === 'client' && companyName
          ? `${companyName}${businessType ? ` (${businessType})` : ''} — ${fullName} (${branchCount} فروع)`
          : `${fullName} (${email})`,
        kind: 'info',
        referenceId: newId,
      });
    }

    const reqRow = ctx.db
      .prepare(`
        SELECT r.id, r.full_name, r.email, r.phone, r.job_title, r.requested_department_id,
               r.account_type, r.company_name, r.business_type, r.branch_count, r.branches_json, r.contacts_json,
               d.name AS requested_department_name, r.note, r.status, r.created_at
        FROM registration_requests r
        LEFT JOIN departments d ON d.id = r.requested_department_id
        WHERE r.id = ?
      `)
      .get(newId);

    sendJson(ctx.res, 201, {
      request: reqRow,
      message: accountType === 'client'
        ? 'تم إرسال طلب تسجيل العميل بنجاح وهو الآن بانتظار موافقة مدير النظام.'
        : 'تم إرسال طلب تسجيل الحساب بنجاح وهو الآن بانتظار موافقة مدير النظام.',
    });
  });

  router.get('/api/registration-requests', requireAuth, requirePermission('approve_registrations'), (ctx) => {
    const requests = ctx.db
      .prepare(`
        SELECT r.id, r.full_name, r.email, r.phone, r.job_title, r.requested_department_id,
               r.account_type, r.company_name, r.business_type, r.branch_count, r.branches_json, r.contacts_json,
               d.name AS requested_department_name, r.note, r.status,
               r.reviewed_by, rv.full_name AS reviewer_name, r.review_note,
               r.created_at, r.reviewed_at
        FROM registration_requests r
        LEFT JOIN departments d ON d.id = r.requested_department_id
        LEFT JOIN employees rv ON rv.id = r.reviewed_by
        ORDER BY CASE r.status WHEN 'pending' THEN 1 WHEN 'approved' THEN 2 ELSE 3 END, r.created_at DESC
      `)
      .all();
    sendJson(ctx.res, 200, { requests });
  });

  router.post('/api/registration-requests/:id/review', requireAuth, requirePermission('approve_registrations'), async (ctx) => {
    const id = Number(ctx.params.id);
    const reqRow = ctx.db.prepare('SELECT * FROM registration_requests WHERE id = ?').get(id);
    if (!reqRow) throw new HttpError(404, 'طلب التسجيل غير موجود');
    if (reqRow.status !== 'pending') {
      throw new HttpError(409, 'تمت مراجعة هذا الطلب مسبقاً');
    }

    const body = await readJsonBody(ctx.req);
    requireFields(body, ['decision']);
    const decision = String(body.decision);
    if (!['approve', 'reject'].includes(decision)) {
      throw new HttpError(400, 'قرار المراجعة غير صالح');
    }
    const now = nowIso();
    const reviewNote = String(body.review_note || '').trim();

    if (decision === 'reject') {
      ctx.db
        .prepare(`
          UPDATE registration_requests
          SET status = 'rejected', reviewed_by = ?, review_note = ?, reviewed_at = ?
          WHERE id = ?
        `)
        .run(ctx.user.id, reviewNote, now, id);
      sendJson(ctx.res, 200, { status: 'rejected', message: 'تم رفض طلب التسجيل' });
      return;
    }

    const isClient = reqRow.account_type === 'client' || body.role === 'client';
    const lic = getLicenseStatus(ctx.db);
    if (!isClient && lic.valid && lic.max_users > 0 && lic.active_users >= lic.max_users) {
      throw new HttpError(402, `تم الوصول للحد الأقصى للمستخدمين في الرخصة (${lic.max_users}). يرجى ترقية الاشتراك.`);
    }
    if (process.env.REQUIRE_ACCOUNT_CODE === 'true') {
      const codeCheck = verifyAccountCode(body.account_code || body.activation_code || '', reqRow.email);
      if (!codeCheck.valid) {
        throw new HttpError(402, codeCheck.reason || 'يتطلب تفعيل الحساب كود تفعيل صادر من المالك.');
      }
    }
    const role = isClient ? 'client' : (['admin', 'supervisor', 'agent'].includes(body.role) ? body.role : 'agent');
    let departmentId = isClient ? null : (body.department_id ? Number(body.department_id) : (reqRow.requested_department_id || null));
    if (departmentId) {
      const deptOk = ctx.db.prepare('SELECT id FROM departments WHERE id = ?').get(departmentId);
      if (!deptOk) departmentId = null;
    }
    let shiftId = isClient ? null : (body.shift_id ? Number(body.shift_id) : null);
    if (shiftId) {
      const shiftOk = ctx.db.prepare('SELECT id FROM shifts WHERE id = ?').get(shiftId);
      if (!shiftOk) shiftId = null;
    }
    if (!isClient && !shiftId) {
      const firstShift = ctx.db.prepare('SELECT id FROM shifts ORDER BY id ASC LIMIT 1').get();
      shiftId = firstShift ? Number(firstShift.id) : null;
    }
    const basePerms = isClient
      ? Object.fromEntries(ALL_PERMISSION_KEYS.map((k) => [k, false]))
      : defaultPermissionsForRole(role);
    if (!isClient && body.permissions && typeof body.permissions === 'object') {
      for (const k of ALL_PERMISSION_KEYS) {
        if (k === 'approve_registrations' && !ctx.user.is_owner) continue;
        if (typeof body.permissions[k] === 'boolean') basePerms[k] = body.permissions[k];
      }
    }

    const countRow = ctx.db.prepare('SELECT COALESCE(MAX(id), 100) AS max_id FROM employees').get();
    const code = isClient ? `CLN-${101 + Number(countRow.max_id)}` : `MSR-${101 + Number(countRow.max_id)}`;
    const color = REG_AVATAR_COLORS[Number(countRow.max_id) % REG_AVATAR_COLORS.length];

    const empInfo = ctx.db
      .prepare(`
        INSERT INTO employees
          (employee_code, full_name, email, phone, password_hash, role, job_title,
           department_id, shift_id, status, avatar_color, permissions_json)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'active', ?, ?)
      `)
      .run(
        code,
        reqRow.full_name,
        reqRow.email,
        reqRow.phone || '',
        reqRow.password_hash,
        role,
        String(body.job_title || reqRow.job_title || (isClient ? 'عميل' : 'موظف')).trim(),
        departmentId,
        shiftId,
        color,
        JSON.stringify(basePerms)
      );

    const empId = Number(empInfo.lastInsertRowid);
    if (isClient) {
      const cInfo = ctx.db
        .prepare('INSERT INTO clients (employee_id, company_name, business_type, branch_count, created_at) VALUES (?, ?, ?, ?, ?)')
        .run(
          empId,
          reqRow.company_name || reqRow.full_name,
          String(reqRow.business_type || '').trim(),
          Math.max(1, Number(reqRow.branch_count || 1)),
          now
        );
      const clientId = Number(cInfo.lastInsertRowid);
      let branches = [];
      let contacts = [];
      try { branches = JSON.parse(reqRow.branches_json || '[]'); } catch { branches = []; }
      try { contacts = JSON.parse(reqRow.contacts_json || '[]'); } catch { contacts = []; }
      for (const b of branches) {
        if (!b || !String(b.name || '').trim()) continue;
        const brInfo = ctx.db
          .prepare('INSERT INTO client_branches (client_id, name, address, lat, lng, created_at) VALUES (?, ?, ?, ?, ?, ?)')
          .run(clientId, String(b.name).trim(), String(b.address || '').trim(), b.lat ?? null, b.lng ?? null, now);
        const branchId = Number(brInfo.lastInsertRowid);
        const mgrName = String(b.manager_name || '').trim();
        const mgrPhone = String(b.manager_phone || '').trim();
        if (mgrName) {
          ctx.db
            .prepare('INSERT INTO client_contacts (client_id, branch_id, full_name, phone, role_label, created_at) VALUES (?, ?, ?, ?, ?, ?)')
            .run(clientId, branchId, mgrName, mgrPhone, `مسؤول ${String(b.name).trim()}`, now);
        }
      }
      for (const c of contacts) {
        if (!c || !String(c.full_name || '').trim()) continue;
        ctx.db
          .prepare('INSERT INTO client_contacts (client_id, full_name, phone, role_label, created_at) VALUES (?, ?, ?, ?, ?)')
          .run(clientId, String(c.full_name).trim(), String(c.phone || '').trim(), String(c.role_label || 'مسؤول فرع').trim(), now);
      }
    }

    ctx.db
      .prepare(`
        UPDATE registration_requests
        SET status = 'approved', reviewed_by = ?, review_note = ?, reviewed_at = ?
        WHERE id = ?
      `)
      .run(ctx.user.id, reviewNote, now, id);

    const created = ctx.db
      .prepare(`
        SELECT e.*, d.name AS department_name, d.settings_json AS department_settings_json,
               s.name AS shift_name, s.start_time AS shift_start_time, s.end_time AS shift_end_time
        FROM employees e
        LEFT JOIN departments d ON d.id = e.department_id
        LEFT JOIN shifts s ON s.id = e.shift_id
        WHERE e.id = ?
      `)
      .get(empId);

    sendJson(ctx.res, 200, {
      status: 'approved',
      employee: sanitizeEmployee(created),
      message: 'تمت الموافقة على الطلب وإنشاء حساب الموظف بنجاح',
    });
  });

  router.post('/api/auth/login', async (ctx) => {
    const body = await readJsonBody(ctx.req);
    requireFields(body, ['email', 'password']);

    const email = String(body.email).trim().toLowerCase();
    const row = ctx.db
      .prepare(`
        SELECT e.*, d.name AS department_name, d.settings_json AS department_settings_json,
               s.name AS shift_name,
               s.start_time AS shift_start_time, s.end_time AS shift_end_time
        FROM employees e
        LEFT JOIN departments d ON d.id = e.department_id
        LEFT JOIN shifts s ON s.id = e.shift_id
        WHERE LOWER(e.email) = ?
      `)
      .get(email);

    if (!row || !verifyPassword(body.password, row.password_hash)) {
      const pendingReq = ctx.db
        .prepare("SELECT status FROM registration_requests WHERE LOWER(email) = ? ORDER BY id DESC LIMIT 1")
        .get(email);
      if (pendingReq?.status === 'pending') {
        throw new HttpError(403, 'طلب تسجيل حسابك ما زال بانتظار موافقة مدير النظام');
      }
      if (pendingReq?.status === 'rejected') {
        throw new HttpError(403, 'تم رفض طلب تسجيل حسابك من قِبل الإدارة');
      }
      throw new HttpError(401, 'البريد الإلكتروني أو كلمة المرور غير صحيحة');
    }
    if (row.status === 'inactive') {
      throw new HttpError(403, 'الحساب غير نشط، يرجى التواصل مع مدير النظام');
    }

    const token = signJwt({ sub: row.id, role: row.role, email: row.email });
    sendJson(ctx.res, 200, {
      token,
      user: sanitizeEmployee(row),
    });
  });

  router.get('/api/auth/me', requireAuth, (ctx) => {
    const unread = ctx.db
      .prepare('SELECT COUNT(*) AS cnt FROM notifications WHERE employee_id = ? AND is_read = 0')
      .get(ctx.user.id);
    sendJson(ctx.res, 200, {
      user: ctx.user,
      unreadNotifications: unread.cnt,
    });
  });

  router.post('/api/auth/change-password', requireAuth, async (ctx) => {
    const body = await readJsonBody(ctx.req);
    requireFields(body, ['currentPassword', 'newPassword']);

    if (String(body.newPassword).length < 6) {
      throw new HttpError(400, 'يجب أن تتكون كلمة المرور الجديدة من 6 أحرف على الأقل');
    }

    const row = ctx.db
      .prepare('SELECT id, password_hash FROM employees WHERE id = ?')
      .get(ctx.user.id);

    if (!verifyPassword(body.currentPassword, row.password_hash)) {
      throw new HttpError(400, 'كلمة المرور الحالية غير صحيحة');
    }

    ctx.db
      .prepare('UPDATE employees SET password_hash = ? WHERE id = ?')
      .run(hashPassword(body.newPassword), ctx.user.id);

    sendJson(ctx.res, 200, { message: 'تم تحديث كلمة المرور بنجاح' });
  });
}
