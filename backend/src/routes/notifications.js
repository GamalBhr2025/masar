import { requireAuth } from '../middleware/auth.js';
import { HttpError, sendJson } from '../utils/http.js';

export function registerNotificationRoutes(router) {
  router.get('/api/notifications', requireAuth, (ctx) => {
    const notifications = ctx.db
      .prepare(`
        SELECT * FROM notifications
        WHERE employee_id = ?
        ORDER BY created_at DESC
        LIMIT 50
      `)
      .all(ctx.user.id);

    const unreadCount = notifications.filter((n) => n.is_read === 0).length;
    sendJson(ctx.res, 200, {
      unreadCount,
      notifications: notifications.map((n) => ({ ...n, is_read: Boolean(n.is_read) })),
    });
  });

  router.patch('/api/notifications/:id/read', requireAuth, (ctx) => {
    const id = Number(ctx.params.id);
    const existing = ctx.db
      .prepare('SELECT * FROM notifications WHERE id = ? AND employee_id = ?')
      .get(id, ctx.user.id);
    if (!existing) throw new HttpError(404, 'الإشعار غير موجود');

    ctx.db.prepare('UPDATE notifications SET is_read = 1 WHERE id = ?').run(id);
    sendJson(ctx.res, 200, { message: 'تم تعليم الإشعار كمقروء' });
  });

  router.post('/api/notifications/read-all', requireAuth, (ctx) => {
    ctx.db
      .prepare('UPDATE notifications SET is_read = 1 WHERE employee_id = ? AND is_read = 0')
      .run(ctx.user.id);
    sendJson(ctx.res, 200, { message: 'تم تعليم جميع الإشعارات كمقروءة' });
  });
}
