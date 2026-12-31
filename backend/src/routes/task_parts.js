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
    const ticket = ctx.db.prepare('SELECT id, ticket_number, leader_id, assignee_id FROM tickets WHERE id = ?').get(ticketId);
    if (!ticket) throw new HttpError(404, 'المهمة غير موجودة');

    const body = await readJsonBody(ctx.req);
    const usages = Array.isArray(body.usages) ? body.usages : [];
    if (usages.length === 0) {
      throw new HttpError(400, 'يرجى تحديد كمية واحدة على الأقل');
    }

    const isMgr = ctx.user.role === 'admin' || ctx.user.role === 'supervisor';
    const isLeader = Number(ticket.leader_id || ticket.assignee_id || 0) === Number(ctx.user.id);
    for (const u of usages) {
      const partId = Number(u.part_id || u.id || 0);
      const part = ctx.db.prepare('SELECT * FROM task_spare_parts WHERE id = ? AND ticket_id = ?').get(partId, ticketId);
      if (!part) throw new HttpError(404, 'القطعة غير مصروفة لهذه المهمة');
      if (part.return_approved) {
        throw new HttpError(409, 'تم اعتماد وإغلاق عهدة هذه القطعة مسبقاً');
      }
      if (!isMgr && !isLeader && part.assigned_to !== null && Number(part.assigned_to) !== Number(ctx.user.id)) {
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

  // 4-Part Task Time Breakdown Report (restarts & accumulates per continuation visit)
  router.get('/api/tickets/:id/time-report', requireAuth, (ctx) => {
    const ticketId = Number(ctx.params.id);
    const ticket = ctx.db.prepare('SELECT * FROM tickets WHERE id = ?').get(ticketId);
    if (!ticket) throw new HttpError(404, 'المهمة غير موجودة');

    const minsBetween = (a, b) => {
      if (!a || !b) return 0;
      const ms = new Date(b).getTime() - new Date(a).getTime();
      return ms > 0 ? Math.round(ms / 60_000) : 0;
    };

    const visits = ctx.db.prepare(`
      SELECT v.*, e.full_name AS technician_name
      FROM task_visits v
      LEFT JOIN employees e ON e.id = v.employee_id
      WHERE v.ticket_id = ?
      ORDER BY v.visit_number ASC, v.id ASC
    `).all(ticketId);

    const buildSlice = (row, nextRow = null, label = '') => {
      const sTrip = row.started_trip_at;
      const arr = row.arrived_at;
      const wStart = row.work_started_at;
      const comp = row.completed_at || row.resolved_at;
      const dep = row.departed_at;

      const outboundTravel = minsBetween(sTrip, arr);
      const returnTravel = nextRow?.started_trip_at ? minsBetween(dep, nextRow.started_trip_at) : 0;
      const travelMinutes = outboundTravel + returnTravel;

      const waitBeforeWork = minsBetween(arr, wStart);
      const wrapAfterWork = minsBetween(comp, dep);
      const atClientOverheadMinutes = waitBeforeWork + wrapAfterWork;

      const actualWorkMinutes = minsBetween(wStart, comp) || Number(row.duration_minutes || 0);

      const startAnchor = sTrip || arr || wStart;
      const endAnchor = dep || comp || wStart;
      const totalTaskMinutes = Math.max(
        minsBetween(startAnchor, endAnchor),
        travelMinutes + atClientOverheadMinutes + actualWorkMinutes
      );

      return {
        label,
        visit_number: row.visit_number || 1,
        technician_name: row.technician_name || '',
        outcome: row.outcome || ticket.status,
        total_task_minutes: totalTaskMinutes,
        travel_minutes: travelMinutes,
        outbound_travel_minutes: outboundTravel,
        return_travel_minutes: returnTravel,
        at_client_overhead_minutes: atClientOverheadMinutes,
        wait_before_work_minutes: waitBeforeWork,
        wrap_after_work_minutes: wrapAfterWork,
        actual_work_minutes: actualWorkMinutes,
      };
    };

    const breakdownVisits = visits.length > 0
      ? visits.map((v, i) => buildSlice(v, visits[i + 1] || null, `الزيارة #${v.visit_number || i + 1}`))
      : [buildSlice(ticket, null, 'الزيارة الأساسية')];

    const totals = breakdownVisits.reduce(
      (acc, v) => ({
        total_task_minutes: acc.total_task_minutes + v.total_task_minutes,
        travel_minutes: acc.travel_minutes + v.travel_minutes,
        outbound_travel_minutes: acc.outbound_travel_minutes + v.outbound_travel_minutes,
        return_travel_minutes: acc.return_travel_minutes + v.return_travel_minutes,
        at_client_overhead_minutes: acc.at_client_overhead_minutes + v.at_client_overhead_minutes,
        wait_before_work_minutes: acc.wait_before_work_minutes + v.wait_before_work_minutes,
        wrap_after_work_minutes: acc.wrap_after_work_minutes + v.wrap_after_work_minutes,
        actual_work_minutes: acc.actual_work_minutes + v.actual_work_minutes,
      }),
      {
        total_task_minutes: 0,
        travel_minutes: 0,
        outbound_travel_minutes: 0,
        return_travel_minutes: 0,
        at_client_overhead_minutes: 0,
        wait_before_work_minutes: 0,
        wrap_after_work_minutes: 0,
        actual_work_minutes: 0,
      }
    );

    sendJson(ctx.res, 200, {
      ticket_id: ticketId,
      ticket_number: ticket.ticket_number,
      expected_minutes: Number(ticket.expected_minutes || 60),
      visits_count: breakdownVisits.length,
      totals,
      visits: breakdownVisits,
    });
  });
}
