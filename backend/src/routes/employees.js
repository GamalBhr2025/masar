import { parseDepartmentSettings, requireAuth, requirePermission, requireRoles, sanitizeEmployee } from '../middleware/auth.js';
import { hashPassword } from '../utils/crypto.js';
import { haversineMeters, isValidCoord } from '../utils/geo.js';
import { HttpError, nowIso, readJsonBody, requireFields, sendJson } from '../utils/http.js';
import {
  ALL_PERMISSION_KEYS,
  PERMISSION_DEFINITIONS,
  defaultPermissionsForRole,
} from '../utils/permissions.js';

const AVATAR_COLORS = ['#0F766E', '#0369A1', '#7C3AED', '#BE185D', '#B45309', '#047857', '#1D4ED8'];

export function registerEmployeeRoutes(router) {
  router.get('/api/permissions/definitions', requireAuth, (ctx) => {
    sendJson(ctx.res, 200, { permissions: PERMISSION_DEFINITIONS });
  });

  router.get('/api/departments', requireAuth, (ctx) => {
    const departments = ctx.db
      .prepare(`
        SELECT d.*,
          m.full_name AS manager_name,
          m.avatar_color AS manager_color,
          (SELECT COUNT(*) FROM employees e WHERE e.department_id = d.id AND e.status != 'inactive') AS employee_count,
          (SELECT COUNT(*) FROM tickets t WHERE t.department_id = d.id AND t.status NOT IN ('resolved', 'closed')) AS open_tickets,
          (SELECT COUNT(*) FROM internal_requests r WHERE r.to_department_id = d.id AND r.status IN ('pending', 'in_progress')) AS incoming_requests
        FROM departments d
        LEFT JOIN employees m ON m.id = d.manager_id
        ORDER BY d.id ASC
      `)
      .all()
      .map((d) => ({ ...d, settings: parseDepartmentSettings(d.settings_json) }));
    sendJson(ctx.res, 200, { departments });
  });

  router.post('/api/departments', requireAuth, requirePermission('manage_departments'), async (ctx) => {
    const body = await readJsonBody(ctx.req);
    requireFields(body, ['name']);
    const settingsJson = JSON.stringify(parseDepartmentSettings(body.settings));
    try {
      const info = ctx.db
        .prepare('INSERT INTO departments (name, description, manager_id, settings_json) VALUES (?, ?, ?, ?)')
        .run(
          String(body.name).trim(),
          String(body.description || '').trim(),
          body.manager_id ? Number(body.manager_id) : null,
          settingsJson
        );
      const department = ctx.db
        .prepare(`
          SELECT d.*, m.full_name AS manager_name
          FROM departments d
          LEFT JOIN employees m ON m.id = d.manager_id
          WHERE d.id = ?
        `)
        .get(Number(info.lastInsertRowid));
      sendJson(ctx.res, 201, {
        department: { ...department, settings: parseDepartmentSettings(department.settings_json) },
      });
    } catch (err) {
      if (String(err.message).includes('UNIQUE')) {
        throw new HttpError(409, 'اسم القسم موجود مسبقاً');
      }
      throw err;
    }
  });

  router.patch('/api/departments/:id', requireAuth, requirePermission('manage_departments'), async (ctx) => {
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM departments WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'القسم غير موجود');

    const body = await readJsonBody(ctx.req);
    const updates = [];
    const params = [];
    if (body.name !== undefined) {
      updates.push('name = ?');
      params.push(String(body.name).trim());
    }
    if (body.description !== undefined) {
      updates.push('description = ?');
      params.push(String(body.description).trim());
    }
    if (body.manager_id !== undefined) {
      updates.push('manager_id = ?');
      params.push(body.manager_id ? Number(body.manager_id) : null);
    }
    if (body.settings !== undefined) {
      updates.push('settings_json = ?');
      params.push(JSON.stringify(parseDepartmentSettings(body.settings)));
    }
    if (!updates.length) throw new HttpError(400, 'لا توجد بيانات للتحديث');

    params.push(id);
    ctx.db.prepare(`UPDATE departments SET ${updates.join(', ')} WHERE id = ?`).run(...params);

    const updated = ctx.db
      .prepare(`
        SELECT d.*, m.full_name AS manager_name
        FROM departments d
        LEFT JOIN employees m ON m.id = d.manager_id
        WHERE d.id = ?
      `)
      .get(id);
    sendJson(ctx.res, 200, {
      department: { ...updated, settings: parseDepartmentSettings(updated.settings_json) },
    });
  });

  router.put('/api/departments/:id/settings', requireAuth, requireRoles('admin'), async (ctx) => {
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM departments WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'القسم غير موجود');

    const body = await readJsonBody(ctx.req);
    const nextSettings = parseDepartmentSettings(body.settings || body);
    ctx.db
      .prepare('UPDATE departments SET settings_json = ? WHERE id = ?')
      .run(JSON.stringify(nextSettings), id);

    const updated = ctx.db
      .prepare(`
        SELECT d.*, m.full_name AS manager_name
        FROM departments d
        LEFT JOIN employees m ON m.id = d.manager_id
        WHERE d.id = ?
      `)
      .get(id);
    sendJson(ctx.res, 200, {
      department: { ...updated, settings: nextSettings },
      message: 'تم حفظ إعدادات القسم وتطبيقها على جميع موظفيه بنجاح',
    });
  });

  router.get('/api/shifts', requireAuth, (ctx) => {
    const shifts = ctx.db.prepare('SELECT * FROM shifts ORDER BY id ASC').all();
    sendJson(ctx.res, 200, { shifts });
  });

  router.get('/api/employees', requireAuth, (ctx) => {
    const { department_id, role, status, search } = ctx.query;
    const clauses = [];
    const params = [];

    if (department_id) {
      clauses.push('e.department_id = ?');
      params.push(Number(department_id));
    }
    if (role) {
      clauses.push('e.role = ?');
      params.push(role);
    }
    if (status) {
      clauses.push('e.status = ?');
      params.push(status);
    }
    if (search) {
      clauses.push('(e.full_name LIKE ? OR e.email LIKE ? OR e.job_title LIKE ? OR e.employee_code LIKE ?)');
      const term = `%${search.trim()}%`;
      params.push(term, term, term, term);
    }

    const whereSql = clauses.length ? `WHERE ${clauses.join(' AND ')}` : '';
    const rows = ctx.db
      .prepare(`
        SELECT e.*, d.name AS department_name, s.name AS shift_name,
               s.start_time AS shift_start_time, s.end_time AS shift_end_time,
               (SELECT COUNT(*) FROM tickets t WHERE t.assignee_id = e.id AND t.status NOT IN ('resolved', 'closed')) AS active_tickets
        FROM employees e
        LEFT JOIN departments d ON d.id = e.department_id
        LEFT JOIN shifts s ON s.id = e.shift_id
        ${whereSql}
        ORDER BY
          CASE e.role WHEN 'admin' THEN 1 WHEN 'supervisor' THEN 2 ELSE 3 END,
          e.id ASC
      `)
      .all(...params);

    sendJson(ctx.res, 200, { employees: rows.map(sanitizeEmployee) });
  });

  router.get('/api/employees/:id', requireAuth, (ctx) => {
    const id = Number(ctx.params.id);
    const row = ctx.db
      .prepare(`
        SELECT e.*, d.name AS department_name, s.name AS shift_name,
               s.start_time AS shift_start_time, s.end_time AS shift_end_time
        FROM employees e
        LEFT JOIN departments d ON d.id = e.department_id
        LEFT JOIN shifts s ON s.id = e.shift_id
        WHERE e.id = ?
      `)
      .get(id);
    if (!row) throw new HttpError(404, 'الموظف غير موجود');

    const stats = ctx.db
      .prepare(`
        SELECT
          COUNT(*) AS total_tickets,
          SUM(CASE WHEN status IN ('resolved', 'closed') THEN 1 ELSE 0 END) AS resolved_tickets,
          SUM(CASE WHEN status IN ('open', 'in_progress', 'waiting') THEN 1 ELSE 0 END) AS open_tickets
        FROM tickets
        WHERE assignee_id = ?
      `)
      .get(id);

    sendJson(ctx.res, 200, {
      employee: sanitizeEmployee(row),
      stats: {
        totalTickets: stats.total_tickets || 0,
        resolvedTickets: stats.resolved_tickets || 0,
        openTickets: stats.open_tickets || 0,
      },
    });
  });

  router.post('/api/employees', requireAuth, requirePermission('manage_employees'), async (ctx) => {
    const body = await readJsonBody(ctx.req);
    requireFields(body, ['full_name', 'email', 'role']);

    const allowedRoles = ['admin', 'supervisor', 'agent'];
    if (!allowedRoles.includes(body.role)) {
      throw new HttpError(400, 'الدور الوظيفي غير صالح');
    }
    if (ctx.user.role !== 'admin' && body.role === 'admin') {
      throw new HttpError(403, 'لا يمكن إنشاء حساب مدير نظام إلا بواسطة مدير النظام');
    }

    const email = String(body.email).trim().toLowerCase();
    const countRow = ctx.db.prepare('SELECT COALESCE(MAX(id), 100) AS max_id FROM employees').get();
    const code = body.employee_code || `MSR-${101 + Number(countRow.max_id)}`;
    const color = body.avatar_color || AVATAR_COLORS[Number(countRow.max_id) % AVATAR_COLORS.length];
    const password = body.password || 'Masar@2026';
    const perms = defaultPermissionsForRole(body.role);

    try {
      const info = ctx.db
        .prepare(`
          INSERT INTO employees
            (employee_code, full_name, email, phone, password_hash, role, job_title,
             department_id, shift_id, status, avatar_color, permissions_json)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        `)
        .run(
          code,
          String(body.full_name).trim(),
          email,
          String(body.phone || '').trim(),
          hashPassword(password),
          body.role,
          String(body.job_title || 'فني دعم فني').trim(),
          body.department_id ? Number(body.department_id) : null,
          body.shift_id ? Number(body.shift_id) : null,
          body.status || 'active',
          color,
          JSON.stringify(perms)
        );

      const created = ctx.db
        .prepare(`
          SELECT e.*, d.name AS department_name, s.name AS shift_name
          FROM employees e
          LEFT JOIN departments d ON d.id = e.department_id
          LEFT JOIN shifts s ON s.id = e.shift_id
          WHERE e.id = ?
        `)
        .get(Number(info.lastInsertRowid));

      sendJson(ctx.res, 201, { employee: sanitizeEmployee(created) });
    } catch (err) {
      if (String(err.message).includes('UNIQUE')) {
        throw new HttpError(409, 'البريد الإلكتروني أو رمز الموظف مستخدم مسبقاً');
      }
      throw err;
    }
  });

  router.patch('/api/employees/:id', requireAuth, requirePermission('manage_employees'), async (ctx) => {
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM employees WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'الموظف غير موجود');

    const body = await readJsonBody(ctx.req);
    if (ctx.user.role !== 'admin' && (existing.role === 'admin' || body.role === 'admin')) {
      throw new HttpError(403, 'لا تملك صلاحية تعديل حساب مدير النظام');
    }

    const updates = [];
    const params = [];
    const fields = ['full_name', 'phone', 'role', 'job_title', 'department_id', 'shift_id', 'status', 'avatar_color'];
    for (const f of fields) {
      if (body[f] !== undefined) {
        updates.push(`${f} = ?`);
        params.push(body[f] === '' && (f === 'department_id' || f === 'shift_id') ? null : body[f]);
      }
    }
    if (body.password) {
      updates.push('password_hash = ?');
      params.push(hashPassword(body.password));
    }
    if (updates.length === 0) throw new HttpError(400, 'لا توجد بيانات للتحديث');

    params.push(id);
    ctx.db.prepare(`UPDATE employees SET ${updates.join(', ')} WHERE id = ?`).run(...params);

    const updated = ctx.db
      .prepare(`
        SELECT e.*, d.name AS department_name, s.name AS shift_name
        FROM employees e
        LEFT JOIN departments d ON d.id = e.department_id
        LEFT JOIN shifts s ON s.id = e.shift_id
        WHERE e.id = ?
      `)
      .get(id);

    sendJson(ctx.res, 200, { employee: sanitizeEmployee(updated) });
  });

  router.put('/api/employees/:id/permissions', requireAuth, requirePermission('manage_permissions'), async (ctx) => {
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM employees WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'الموظف غير موجود');

    const body = await readJsonBody(ctx.req);
    const incoming = body.permissions;
    if (!incoming || typeof incoming !== 'object') {
      throw new HttpError(400, 'يجب إرسال كائن الصلاحيات permissions');
    }

    const base = defaultPermissionsForRole(existing.role);
    const prevParsed = existing.permissions_json ? (() => { try { return JSON.parse(existing.permissions_json); } catch { return {}; } })() : {};
    const clean = { ...base };
    for (const key of ALL_PERMISSION_KEYS) {
      if (key === 'approve_registrations' && !ctx.user.is_owner) {
        if (typeof incoming[key] === 'boolean' && incoming[key] !== Boolean(prevParsed[key])) {
          throw new HttpError(403, 'صلاحية تفعيل الحسابات الجديدة يتحكم بها المالك فقط');
        }
        clean[key] = Boolean(prevParsed[key]);
        continue;
      }
      if (typeof incoming[key] === 'boolean') {
        clean[key] = incoming[key];
      }
    }

    ctx.db
      .prepare('UPDATE employees SET permissions_json = ? WHERE id = ?')
      .run(JSON.stringify(clean), id);

    const updated = ctx.db
      .prepare(`
        SELECT e.*, d.name AS department_name, s.name AS shift_name
        FROM employees e
        LEFT JOIN departments d ON d.id = e.department_id
        LEFT JOIN shifts s ON s.id = e.shift_id
        WHERE e.id = ?
      `)
      .get(id);

    sendJson(ctx.res, 200, { employee: sanitizeEmployee(updated) });
  });

  router.patch('/api/employees/:id/location', requireAuth, async (ctx) => {
    const id = Number(ctx.params.id);
    if (ctx.user.id !== id && ctx.user.role !== 'admin') {
      throw new HttpError(403, 'لا يمكنك تحديث موقع موظف آخر');
    }
    const body = await readJsonBody(ctx.req);
    const lat = Number(body.lat);
    const lng = Number(body.lng);
    if (!isValidCoord(lat, lng)) {
      throw new HttpError(400, 'إحداثيات الموقع غير صالحة');
    }
    const now = nowIso();
    ctx.db
      .prepare('UPDATE employees SET current_lat = ?, current_lng = ?, location_updated_at = ? WHERE id = ?')
      .run(lat, lng, now, id);

    let autoReturnedTickets = 0;
    const zone = ctx.db
      .prepare('SELECT lat, lng, radius_meters FROM geofence_zones WHERE is_active = 1 ORDER BY id ASC LIMIT 1')
      .get();
    if (zone && isValidCoord(Number(zone.lat), Number(zone.lng))) {
      const dist = haversineMeters(lat, lng, Number(zone.lat), Number(zone.lng));
      if (dist <= Number(zone.radius_meters || 200)) {
        const res = ctx.db
          .prepare(`
            UPDATE tickets
            SET field_status = 'returned_to_company',
                returned_to_company_at = ?,
                return_eta_minutes = 0,
                updated_at = ?
            WHERE assignee_id = ?
              AND field_status = 'returning_to_company'
              AND returned_to_company_at IS NULL
          `)
          .run(now, now, id);
        autoReturnedTickets = res.changes || 0;
      }
    }

    sendJson(ctx.res, 200, { lat, lng, location_updated_at: now, auto_returned_tickets: autoReturnedTickets });
  });
}
