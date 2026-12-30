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
             e.full_name AS creator_name,
             ae.full_name AS assigned_to_name,
             ap.full_name AS approved_by_name
      FROM internal_requests r
      LEFT JOIN departments fd ON fd.id = r.from_department_id
      LEFT JOIN departments td ON td.id = r.to_department_id
      LEFT JOIN employees e ON e.id = r.created_by
      LEFT JOIN employees ae ON ae.id = r.assigned_to
      LEFT JOIN employees ap ON ap.id = r.approved_by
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
      // Regular employees see their own submitted requests AND requests assigned to them
      clauses.push('(r.created_by = ? OR r.assigned_to = ?)');
      params.push(ctx.user.id, ctx.user.id);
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
               e.full_name AS creator_name,
               ae.full_name AS assigned_to_name,
               ap.full_name AS approved_by_name
        FROM internal_requests r
        LEFT JOIN departments fd ON fd.id = r.from_department_id
        LEFT JOIN departments td ON td.id = r.to_department_id
        LEFT JOIN employees e ON e.id = r.created_by
        LEFT JOIN employees ae ON ae.id = r.assigned_to
        LEFT JOIN employees ap ON ap.id = r.approved_by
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
    const parentReqId = body.parent_request_id ? Number(body.parent_request_id) : null;

    const info = ctx.db
      .prepare(`
        INSERT INTO internal_requests
          (request_number, title, description, request_type, priority, status,
           from_department_id, to_department_id, created_by, parent_request_id, transfer_history_json, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, 'pending', ?, ?, ?, ?, '[]', ?, ?)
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
        parentReqId,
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
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM internal_requests WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'الطلب الداخلي غير موجود');

    const isMgr = isRequestManager(ctx.db, ctx.user);
    const isAssignee = existing.assigned_to && existing.assigned_to === ctx.user.id;
    const body = await readJsonBody(ctx.req);

    // Assignee (non-manager) is allowed ONLY to mark their assigned request as fulfilled
    if (!isMgr && !(isAssignee && body.status === 'fulfilled')) {
      throw new HttpError(403, 'فقط المديرون ومديرو الأقسام يمكنهم تعديل حالة الطلبات الداخلية');
    }

    const updates = [];
    const params = [];
    const now = nowIso();
    let nextStatus = null;
    const resolutionNote = body.resolution_note !== undefined ? String(body.resolution_note).trim() : '';
    const rejectionReason = body.rejection_reason !== undefined
      ? String(body.rejection_reason).trim()
      : resolutionNote;
    const history = safeParseArray(existing.transfer_history_json);
    let historyChanged = false;

    if (body.status !== undefined) {
      if (!['pending', 'in_progress', 'transferred', 'fulfilled', 'rejected'].includes(body.status)) {
        throw new HttpError(400, 'حالة الطلب غير صالحة');
      }
      if (body.status === 'rejected' && !rejectionReason) {
        throw new HttpError(400, 'يجب ذكر سبب الرفض');
      }
      nextStatus = body.status;
      updates.push('status = ?');
      params.push(body.status);

      if (body.status === 'in_progress') {
        updates.push('approved_by = ?', 'approved_at = ?');
        params.push(ctx.user.id, now);
        history.push({ from: existing.status, to: 'in_progress', by: ctx.user.full_name, reason: resolutionNote || 'تمت الموافقة وبدء التنفيذ', at: now });
        historyChanged = true;
      } else if (body.status === 'fulfilled') {
        updates.push('completed_at = ?');
        params.push(now);
        if (!existing.approved_by) {
          updates.push('approved_by = ?', 'approved_at = ?');
          params.push(ctx.user.id, now);
        }
        history.push({ from: existing.status, to: 'fulfilled', by: ctx.user.full_name, reason: resolutionNote || 'تم تنفيذ الطلب', at: now });
        historyChanged = true;
      } else if (body.status === 'rejected') {
        updates.push('rejection_reason = ?');
        params.push(rejectionReason);
        history.push({ from: existing.status, to: 'rejected', by: ctx.user.full_name, reason: rejectionReason, at: now });
        historyChanged = true;
      }
    }

    if (body.assigned_to !== undefined) {
      const assigneeId = body.assigned_to ? Number(body.assigned_to) : null;
      updates.push('assigned_to = ?');
      params.push(assigneeId);
      if (assigneeId && assigneeId !== existing.assigned_to) {
        createNotification(ctx.db, {
          employeeId: assigneeId,
          title: `تم إسناد طلب داخلي لك (${existing.request_number})`,
          body: existing.title,
          kind: 'request',
          referenceId: id,
        });
      }
    }

    if (body.resolution_note !== undefined) {
      updates.push('resolution_note = ?');
      params.push(resolutionNote || rejectionReason);
    } else if (nextStatus === 'rejected') {
      updates.push('resolution_note = ?');
      params.push(rejectionReason);
    }

    if (historyChanged) {
      updates.push('transfer_history_json = ?');
      params.push(JSON.stringify(history));
    }
    if (updates.length === 0) throw new HttpError(400, 'لا توجد تغييرات للحفظ');

    updates.push('updated_at = ?');
    params.push(now, id);
    ctx.db.prepare(`UPDATE internal_requests SET ${updates.join(', ')} WHERE id = ?`).run(...params);

    if (existing.created_by && (nextStatus === 'in_progress' || nextStatus === 'fulfilled' || nextStatus === 'rejected')) {
      const title = nextStatus === 'in_progress'
        ? `تمت الموافقة على طلبك (${existing.request_number}) وجاري التنفيذ`
        : nextStatus === 'fulfilled'
          ? `تم تنفيذ طلبك (${existing.request_number})`
          : `تم رفض طلبك (${existing.request_number})`;
      createNotification(ctx.db, {
        employeeId: existing.created_by,
        title,
        body: nextStatus === 'rejected' ? rejectionReason : (resolutionNote || existing.title),
        kind: 'request',
        referenceId: id,
      });
    }
    if (nextStatus === 'fulfilled' && existing.approved_by && existing.approved_by !== ctx.user.id) {
      createNotification(ctx.db, {
        employeeId: existing.approved_by,
        title: `تم تنفيذ الطلب ${existing.request_number}`,
        body: `أنهى ${ctx.user.full_name} تنفيذ الطلب: ${existing.title}`,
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
    requireFields(body, ['to_department_id', 'reason']);
    const toDeptId = Number(body.to_department_id);
    const reason = String(body.reason).trim();

    const fromDept = ctx.db.prepare('SELECT name FROM departments WHERE id = ?').get(existing.to_department_id);
    const toDept = ctx.db.prepare('SELECT id, name, manager_id FROM departments WHERE id = ?').get(toDeptId);
    if (!toDept) throw new HttpError(404, 'القسم المستهدف غير موجود');

    const history = safeParseArray(existing.transfer_history_json);
    const now = nowIso();
    history.push({
      from: fromDept?.name || 'غير محدد',
      to: toDept.name,
      by: ctx.user.full_name,
      reason,
      at: now,
    });

    ctx.db
      .prepare(`
        UPDATE internal_requests
        SET to_department_id = ?, status = 'transferred', transfer_history_json = ?, updated_at = ?
        WHERE id = ?
      `)
      .run(toDeptId, JSON.stringify(history), now, id);

    if (toDept.manager_id && toDept.manager_id !== ctx.user.id) {
      createNotification(ctx.db, {
        employeeId: toDept.manager_id,
        title: `تم تحويل الطلب الداخلي ${existing.request_number} لقسمكم`,
        body: `${existing.title} — ${reason}`,
        kind: 'request',
        referenceId: id,
      });
    }

    sendJson(ctx.res, 200, { request: loadRequest(ctx.db, id) });
  });
}
