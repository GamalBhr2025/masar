import { createNotification } from '../db/database.js';
import { requireAuth, requirePermission } from '../middleware/auth.js';
import { HttpError, nowIso, readJsonBody, requireFields, sendJson } from '../utils/http.js';

function safeParseArray(str) {
  if (!str) return [];
  try {
    const v = JSON.parse(str);
    return Array.isArray(v) ? v : [];
  } catch {
    return [];
  }
}

function loadRequest(db, id) {
  const row = db
    .prepare(`
      SELECT r.*,
             fd.name AS from_department_name,
             td.name AS to_department_name,
             e.full_name AS creator_name
      FROM internal_requests r
      LEFT JOIN departments fd ON fd.id = r.from_department_id
      LEFT JOIN departments td ON td.id = r.to_department_id
      LEFT JOIN employees e ON e.id = r.created_by
      WHERE r.id = ?
    `)
    .get(id);
  if (!row) return null;
  return {
    ...row,
    transfer_history: safeParseArray(row.transfer_history_json),
  };
}

function isRequestManager(db, user) {
  if (!user) return false;
  if (user.role === 'admin' || user.role === 'supervisor') return true;
  const managed = db.prepare('SELECT id FROM departments WHERE manager_id = ? LIMIT 1').get(user.id);
  return Boolean(managed);
}

export function registerInternalRequestRoutes(router) {
  router.get('/api/internal-requests', requireAuth, (ctx) => {
    const { status, to_department_id } = ctx.query;
    const isMgr = isRequestManager(ctx.db, ctx.user);
    const clauses = [];
    const params = [];

    if (!isMgr) {
      // Regular employees see ONLY their own submitted requests
      clauses.push('r.created_by = ?');
      params.push(ctx.user.id);
    }
    if (status) {
      clauses.push('r.status = ?');
      params.push(status);
    }
    if (to_department_id) {
      clauses.push('r.to_department_id = ?');
      params.push(Number(to_department_id));
    }
    const whereSql = clauses.length ? `WHERE ${clauses.join(' AND ')}` : '';
    const rows = ctx.db
      .prepare(`
        SELECT r.*,
               fd.name AS from_department_name,
               td.name AS to_department_name,
               e.full_name AS creator_name
        FROM internal_requests r
        LEFT JOIN departments fd ON fd.id = r.from_department_id
        LEFT JOIN departments td ON td.id = r.to_department_id
        LEFT JOIN employees e ON e.id = r.created_by
        ${whereSql}
        ORDER BY CASE r.status WHEN 'pending' THEN 1 WHEN 'in_progress' THEN 2 WHEN 'transferred' THEN 3 WHEN 'fulfilled' THEN 4 ELSE 5 END, r.created_at DESC
      `)
      .all(...params);

    sendJson(ctx.res, 200, {
      isManager: isMgr,
      requests: rows.map((r) => ({
        ...r,
        transfer_history: safeParseArray(r.transfer_history_json),
      })),
    });
  });

  router.post('/api/internal-requests', requireAuth, async (ctx) => {
    const body = await readJsonBody(ctx.req);
    requireFields(body, ['title', 'description', 'from_department_id', 'to_department_id']);

    const last = ctx.db.prepare('SELECT COALESCE(MAX(id), 0) AS max_id FROM internal_requests').get();
    const requestNumber = `REQ-${301 + Number(last.max_id)}`;
    const now = nowIso();
    const priority = ['low', 'medium', 'high', 'critical'].includes(body.priority) ? body.priority : 'medium';

    const info = ctx.db
      .prepare(`
        INSERT INTO internal_requests
          (request_number, title, description, request_type, priority, status,
           from_department_id, to_department_id, created_by, transfer_history_json, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, 'pending', ?, ?, ?, '[]', ?, ?)
      `)
      .run(
        requestNumber,
        String(body.title).trim(),
        String(body.description).trim(),
        String(body.request_type || 'spare_part').trim(),
        priority,
        Number(body.from_department_id),
        Number(body.to_department_id),
        ctx.user.id,
        now,
        now
      );

    const newId = Number(info.lastInsertRowid);
    const targetDept = ctx.db
      .prepare('SELECT name, manager_id FROM departments WHERE id = ?')
      .get(Number(body.to_department_id));
    if (targetDept?.manager_id && targetDept.manager_id !== ctx.user.id) {
      createNotification(ctx.db, {
        employeeId: targetDept.manager_id,
        title: `طلب داخلي جديد (${requestNumber})`,
        body: String(body.title).trim(),
        kind: 'request',
        referenceId: newId,
      });
    }

    sendJson(ctx.res, 201, { request: loadRequest(ctx.db, newId) });
  });

  router.patch('/api/internal-requests/:id', requireAuth, async (ctx) => {
    if (!isRequestManager(ctx.db, ctx.user)) {
      throw new HttpError(403, 'فقط المديرون ومديرو الأقسام يمكنهم الموافقة أو رفض الطلبات الداخلية');
    }
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM internal_requests WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'الطلب الداخلي غير موجود');

    const body = await readJsonBody(ctx.req);
    const updates = [];
    const params = [];
    let nextStatus = null;
    const resolutionNote = body.resolution_note !== undefined ? String(body.resolution_note).trim() : '';

    if (body.status !== undefined) {
      if (!['pending', 'in_progress', 'transferred', 'fulfilled', 'rejected'].includes(body.status)) {
        throw new HttpError(400, 'حالة الطلب غير صالحة');
      }
      nextStatus = body.status;
      updates.push('status = ?');
      params.push(body.status);
    }
    if (body.resolution_note !== undefined) {
      updates.push('resolution_note = ?');
      params.push(resolutionNote);
    }
    if (updates.length === 0) throw new HttpError(400, 'لا توجد تغييرات للحفظ');

    updates.push('updated_at = ?');
    params.push(nowIso(), id);
    ctx.db.prepare(`UPDATE internal_requests SET ${updates.join(', ')} WHERE id = ?`).run(...params);

    // Notify requester ONLY on approval ('fulfilled') or rejection ('rejected')
    if (existing.created_by && (nextStatus === 'fulfilled' || nextStatus === 'rejected')) {
      const approved = nextStatus === 'fulfilled';
      createNotification(ctx.db, {
        employeeId: existing.created_by,
        title: approved
          ? `تمت الموافقة على طلبك (${existing.request_number})`
          : `تم رفض طلبك (${existing.request_number})`,
        body: resolutionNote || (approved ? existing.title : 'تم رفض الطلب من قِبل الإدارة.'),
        kind: 'request',
        referenceId: id,
      });
    }

    sendJson(ctx.res, 200, { request: loadRequest(ctx.db, id) });
  });

  router.post('/api/internal-requests/:id/transfer', requireAuth, async (ctx) => {
    if (!isRequestManager(ctx.db, ctx.user)) {
      throw new HttpError(403, 'فقط المديرون ومديرو الأقسام يمكنهم تحويل الطلبات الداخلية');
    }
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM internal_requests WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'الطلب الداخلي غير موجود');

    const body = await readJsonBody(ctx.req);
    requireFields(body, ['to_department_id']);
    const toDeptId = Number(body.to_department_id);

    const fromDept = ctx.db.prepare('SELECT name FROM departments WHERE id = ?').get(existing.to_department_id);
    const toDept = ctx.db.prepare('SELECT id, name, manager_id FROM departments WHERE id = ?').get(toDeptId);
    if (!toDept) throw new HttpError(404, 'القسم المستهدف غير موجود');

    const history = safeParseArray(existing.transfer_history_json);
    const now = nowIso();
    history.push({
      from: fromDept?.name || 'غير محدد',
      to: toDept.name,
      by: ctx.user.full_name,
      reason: String(body.reason || 'تحويل للاختصاص').trim(),
      at: now,
    });

    ctx.db
      .prepare(`
        UPDATE internal_requests
        SET to_department_id = ?, status = 'transferred', transfer_history_json = ?, updated_at = ?
        WHERE id = ?
      `)
      .run(toDeptId, JSON.stringify(history), now, id);

    // Notify ONLY target department manager (do NOT notify regular requester on internal transfer)
    if (toDept.manager_id && toDept.manager_id !== ctx.user.id) {
      createNotification(ctx.db, {
        employeeId: toDept.manager_id,
        title: `تم تحويل الطلب الداخلي ${existing.request_number} لقسمكم`,
        body: `${existing.title} — ${body.reason || ''}`,
        kind: 'request',
        referenceId: id,
      });
    }

    sendJson(ctx.res, 200, { request: loadRequest(ctx.db, id) });
  });
}
