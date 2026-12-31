import { createNotification } from '../db/database.js';
import { requireAuth, requireRoles } from '../middleware/auth.js';
import { HttpError, nowIso, readJsonBody, sendJson } from '../utils/http.js';

function loadTicketParts(db, ticketId) {
  const rows = db.prepare(`
    SELECT p.*,
           i.sku,
           i.name AS item_name,
           i.unit_label,
           i.quantity AS current_stock,
           i.min_quantity,
           e.full_name AS assigned_name,
           a.full_name AS approved_by_name
    FROM task_spare_parts p
    JOIN inventory_items i ON i.id = p.inventory_item_id
    LEFT JOIN employees e ON e.id = p.assigned_to
    LEFT JOIN employees a ON a.id = p.approved_by
    WHERE p.ticket_id = ?
    ORDER BY p.id ASC
  `).all(ticketId);

  let totalDispatched = 0;
  let totalUsed = 0;
  let totalReturned = 0;
  let pendingReturns = 0;

  const parts = rows.map((r) => {
    const dispatched = Number(r.dispatched_qty || 0);
    const used = Number(r.used_qty || 0);
    const returned = Math.max(0, dispatched - used);
    totalDispatched += dispatched;
    totalUsed += used;
    totalReturned += returned;
    if (!r.return_approved && returned > 0) pendingReturns += returned;
    return {
      ...r,
      dispatched_qty: dispatched,
      used_qty: used,
      returned_qty: returned,
      return_approved: Boolean(r.return_approved),
      is_shared: r.assigned_to === null,
    };
  });

  return {
    parts,
    summary: {
      total_dispatched: totalDispatched,
      total_used: totalUsed,
      total_returned: totalReturned,
      pending_returns: pendingReturns,
    },
  };
}

export function registerTaskPartsRoutes(router) {
  // List dispatched/used/returned spare parts for a task
  router.get('/api/tickets/:id/parts', requireAuth, (ctx) => {
    const ticketId = Number(ctx.params.id);
    const ticket = ctx.db.prepare('SELECT id FROM tickets WHERE id = ?').get(ticketId);
    if (!ticket) throw new HttpError(404, 'المهمة غير موجودة');
    sendJson(ctx.res, 200, loadTicketParts(ctx.db, ticketId));
  });

  // Supervisor/Admin dispatches spare part(s) from inventory to the task (shared or specific technician)
  router.post('/api/tickets/:id/parts', requireAuth, requireRoles('admin', 'supervisor'), async (ctx) => {
    const ticketId = Number(ctx.params.id);
    const ticket = ctx.db.prepare('SELECT id, ticket_number FROM tickets WHERE id = ?').get(ticketId);
    if (!ticket) throw new HttpError(404, 'المهمة غير موجودة');

    const body = await readJsonBody(ctx.req);
    const inventoryItemId = Number(body.inventory_item_id || 0);
    const qty = Math.round(Number(body.dispatched_qty || body.quantity || 0));
    const assignedTo = body.assigned_to ? Number(body.assigned_to) : null;
    const note = String(body.note || '').trim();

    if (!inventoryItemId || !Number.isFinite(qty) || qty <= 0) {
      throw new HttpError(400, 'يرجى اختيار القطعة وتحديد كمية صحيحة أكبر من صفر');
    }

    const item = ctx.db.prepare('SELECT * FROM inventory_items WHERE id = ?').get(inventoryItemId);
    if (!item) throw new HttpError(404, 'الصنف غير موجود في المخزون');
    if (Number(item.quantity) < qty) {
      throw new HttpError(400, `الرصيد المتاح (${item.quantity} ${item.unit_label}) غير كافٍ لصرف ${qty}`);
    }

    const now = nowIso();
    const newStock = Number(item.quantity) - qty;
    ctx.db.prepare('UPDATE inventory_items SET quantity = ?, updated_at = ? WHERE id = ?').run(newStock, now, inventoryItemId);

    const info = ctx.db.prepare(`
      INSERT INTO task_spare_parts
        (ticket_id, inventory_item_id, assigned_to, dispatched_qty, used_qty, returned_qty, return_approved, note, created_at)
      VALUES (?, ?, ?, ?, 0, ?, 0, ?, ?)
    `).run(ticketId, inventoryItemId, assignedTo, qty, qty, note, now);

    if (newStock <= Number(item.min_quantity)) {
      const mgrs = ctx.db.prepare("SELECT id FROM employees WHERE role IN ('admin', 'supervisor') AND status = 'active'").all();
      for (const m of mgrs) {
        createNotification(ctx.db, {
          employeeId: m.id,
          title: `تنبيه نقص مخزون: ${item.name}`,
          body: `تم صرف ${qty} للمهمة ${ticket.ticket_number}، المتبقي في المخزن ${newStock} ${item.unit_label}.`,
          kind: 'info',
          referenceId: ticketId,
        });
      }
    }

    sendJson(ctx.res, 201, {
      part_id: Number(info.lastInsertRowid),
      ...loadTicketParts(ctx.db, ticketId),
      message: `تم صرف ${qty} ${item.unit_label} من «${item.name}» للمهمة ${ticket.ticket_number}`,
    });
  });

  // Technician records actually used quantity from dispatched parts on this task
  router.post('/api/tickets/:id/parts/usage', requireAuth, async (ctx) => {
    const ticketId = Number(ctx.params.id);
    const ticket = ctx.db.prepare('SELECT id, ticket_number FROM tickets WHERE id = ?').get(ticketId);
    if (!ticket) throw new HttpError(404, 'المهمة غير موجودة');

    const body = await readJsonBody(ctx.req);
    const usages = Array.isArray(body.usages) ? body.usages : [];
    if (usages.length === 0) {
      throw new HttpError(400, 'يرجى تحديد كمية واحدة على الأقل');
    }

    const isMgr = ctx.user.role === 'admin' || ctx.user.role === 'supervisor';
    for (const u of usages) {
      const partId = Number(u.part_id || u.id || 0);
      const part = ctx.db.prepare('SELECT * FROM task_spare_parts WHERE id = ? AND ticket_id = ?').get(partId, ticketId);
      if (!part) throw new HttpError(404, 'القطعة غير مصروفة لهذه المهمة');
      if (part.return_approved) {
        throw new HttpError(409, 'تم اعتماد وإغلاق عهدة هذه القطعة مسبقاً');
      }
      if (!isMgr && part.assigned_to !== null && Number(part.assigned_to) !== Number(ctx.user.id)) {
        throw new HttpError(403, 'هذه القطعة عهدة شخصية لفني آخر');
      }
      const usedQty = Math.round(Number(u.used_qty ?? 0));
      if (!Number.isFinite(usedQty) || usedQty < 0 || usedQty > Number(part.dispatched_qty)) {
        throw new HttpError(400, `الكمية المستخدمة يجب أن تكون بين 0 و ${part.dispatched_qty}`);
      }
      const returnedQty = Number(part.dispatched_qty) - usedQty;
      const note = u.note !== undefined ? String(u.note).trim() : part.note;
      ctx.db.prepare(`
        UPDATE task_spare_parts
        SET used_qty = ?, returned_qty = ?, note = ?
        WHERE id = ?
      `).run(usedQty, returnedQty, note, partId);
    }

    const data = loadTicketParts(ctx.db, ticketId);
    sendJson(ctx.res, 200, {
      ...data,
      message: 'تم تسجيل قطع الغيار المستخدمة وحساب الراجع تلقائياً',
    });
  });

  // Supervisor/Admin approves return reconciliation -> adds unused qty back to inventory once
  router.post('/api/tickets/:id/parts/approve-return', requireAuth, requireRoles('admin', 'supervisor'), async (ctx) => {
    const ticketId = Number(ctx.params.id);
    const ticket = ctx.db.prepare('SELECT id, ticket_number FROM tickets WHERE id = ?').get(ticketId);
    if (!ticket) throw new HttpError(404, 'المهمة غير موجودة');

    const pending = ctx.db.prepare(`
      SELECT * FROM task_spare_parts
      WHERE ticket_id = ? AND return_approved = 0
    `).all(ticketId);

    const now = nowIso();
    let totalReturnedAdded = 0;
    for (const p of pending) {
      const returnedQty = Math.max(0, Number(p.dispatched_qty) - Number(p.used_qty));
      if (returnedQty > 0) {
        ctx.db.prepare(`
          UPDATE inventory_items
          SET quantity = quantity + ?, updated_at = ?
          WHERE id = ?
        `).run(returnedQty, now, p.inventory_item_id);
        totalReturnedAdded += returnedQty;
      }
      ctx.db.prepare(`
        UPDATE task_spare_parts
        SET returned_qty = ?, return_approved = 1, approved_by = ?, approved_at = ?
        WHERE id = ?
      `).run(returnedQty, ctx.user.id, now, p.id);
    }

    sendJson(ctx.res, 200, {
      returned_added_to_stock: totalReturnedAdded,
      ...loadTicketParts(ctx.db, ticketId),
      message: totalReturnedAdded > 0
        ? `تم اعتماد المطابقة وإرجاع ${totalReturnedAdded} قطعة إلى رصيد المخزون`
        : 'تم اعتماد مطابقة قطع الغيار (لا يوجد مرتجع)',
    });
  });
}
