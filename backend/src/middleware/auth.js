import { verifyJwt } from '../utils/crypto.js';
import { HttpError } from '../utils/http.js';
import { hasPermission, parsePermissions } from '../utils/permissions.js';

export function sanitizeEmployee(row) {
  if (!row) return null;
  const { password_hash, permissions_json, ...safe } = row;
  return {
    ...safe,
    permissions: parsePermissions(row.role, permissions_json),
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
      SELECT e.*, d.name AS department_name, s.name AS shift_name,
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
