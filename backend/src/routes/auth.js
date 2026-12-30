import { requireAuth, sanitizeEmployee } from '../middleware/auth.js';
import { hashPassword, signJwt, verifyPassword } from '../utils/crypto.js';
import { HttpError, readJsonBody, requireFields, sendJson } from '../utils/http.js';

export function registerAuthRoutes(router) {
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
