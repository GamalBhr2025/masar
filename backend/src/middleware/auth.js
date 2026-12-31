import { verifyJwt } from '../utils/crypto.js';
import { HttpError } from '../utils/http.js';
import { hasPermission, parsePermissions } from '../utils/permissions.js';

export function parseDepartmentSettings(rawJson) {
  const defaults = {
    home_screen: 'default', // 'default' | 'attendance' | 'tasks' | 'map' | 'requests'
    view_all_attendance: false,
    approve_outside_attendance: false,
    view_map: false,
    view_task_routes: false,
    manage_tasks: false,
    view_evaluations: false,
    manage_internal_requests: true,
    approve_leaves: false,
    manage_employees: false,
    show_leaves: true,
  };
  if (!rawJson) return defaults;
  try {
    const parsed = typeof rawJson === 'string' ? JSON.parse(rawJson) : rawJson;
    if (!parsed || typeof parsed !== 'object') return defaults;
    const out = { ...defaults };
    if (typeof parsed.home_screen === 'string') out.home_screen = parsed.home_screen;
    for (const k of Object.keys(defaults)) {
      if (k !== 'home_screen' && typeof parsed[k] === 'boolean') {
        out[k] = parsed[k];
      }
    }
    return out;
  } catch {
    return defaults;
  }
}

export function sanitizeEmployee(row) {
  if (!row) return null;
  const { password_hash, permissions_json, department_settings_json, ...safe } = row;
  const deptSettings = parseDepartmentSettings(department_settings_json);
  const perms = parsePermissions(row.role, permissions_json);

  // Inherit department-level enabled permissions automatically for linked employees
  for (const k of [
    'view_all_attendance',
    'approve_outside_attendance',
    'view_map',
    'view_task_routes',
    'manage_tasks',
    'view_evaluations',
    'manage_internal_requests',
    'approve_leaves',
    'manage_employees',
  ]) {
    if (deptSettings[k] === true) {
      perms[k] = true;
    }
  }

  return {
    ...safe,
    is_owner: Boolean(row.is_owner),
    permissions: perms,
    department_home_screen: deptSettings.home_screen,
    department_settings: deptSettings,
  };
}

export function requireAuth(ctx) {
  const authHeader = ctx.req.headers.authorization || '';
  if (!authHeader.startsWith('Bearer ')) {
    throw new HttpError(401, 'يجب تسجيل الدخول للوصول إلى هذه الخدمة');
  }
  const token = authHeader.slice(7).trim();
  const payload = verifyJwt(token);
  if (!payload || !payload.sub) {
    throw new HttpError(401, 'جلسة الدخول غير صالحة أو منتهية الصلاحية');
  }

  const employee = ctx.db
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
    .get(Number(payload.sub));

  if (!employee) {
    throw new HttpError(401, 'الحساب غير موجود');
  }
  if (employee.status === 'inactive') {
    throw new HttpError(403, 'هذا الحساب موقوف حالياً');
  }
  ctx.user = sanitizeEmployee(employee);
}

export function requireRoles(...allowedRoles) {
  return (ctx) => {
    if (!ctx.user) requireAuth(ctx);
    if (!allowedRoles.includes(ctx.user.role)) {
      throw new HttpError(403, 'ليس لديك الصلاحية لتنفيذ هذا الإجراء');
    }
  };
}

export function requirePermission(permKey) {
  return (ctx) => {
    if (!ctx.user) requireAuth(ctx);
    if (!hasPermission(ctx.user, permKey)) {
      throw new HttpError(403, 'لا تملك الصلاحية المطلوبة لتنفيذ هذا الإجراء');
    }
  };
}

export function requireOwner(ctx) {
  if (!ctx.user) requireAuth(ctx);
  if (!ctx.user.is_owner) {
    throw new HttpError(403, 'هذا الإجراء حصري لمالك التطبيق فقط');
  }
}
