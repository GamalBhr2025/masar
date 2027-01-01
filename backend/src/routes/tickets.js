import { computeSlaDeadlines, createNotification } from '../db/database.js';
import { requireAuth, requirePermission } from '../middleware/auth.js';
import { haversineMeters, isValidCoord } from '../utils/geo.js';
import { HttpError, nowIso, readJsonBody, requireFields, sendJson } from '../utils/http.js';
import { hasPermission } from '../utils/permissions.js';

export const VALID_FIELD_STATUSES = [
  'assigned',
  'accepted',
  'rejected',
  'started_trip',
  'arrived',
  'work_started',
  'paused_later',
  'completed',
  'departed',
  'returning_to_company',
  'returned_to_company',
];

function safeParseArray(str) {
  if (!str) return [];
  try {
    const v = JSON.parse(str);
    return Array.isArray(v) ? v : [];
  } catch {
    return [];
  }
}

function enrichTicket(db, row) {
  if (!row) return null;
  const now = Date.now();
  const isClosed = row.status === 'resolved' || row.status === 'closed';
  const resolveDueMs = new Date(row.sla_resolve_due_at).getTime();
  const responseDueMs = new Date(row.sla_response_due_at).getTime();
  const resolvedAtMs = row.resolved_at ? new Date(row.resolved_at).getTime() : now;
  const firstRespMs = row.first_responded_at ? new Date(row.first_responded_at).getTime() : now;

  let slaState = 'on_track';
  if (resolvedAtMs > resolveDueMs) {
    slaState = 'breached';
  } else if (!isClosed && resolveDueMs - now < 60 * 60_000) {
    slaState = 'at_risk';
  }

  const assistantIds = safeParseArray(row.assistant_ids_json);
  let assistants = [];
  if (assistantIds.length > 0 && db) {
    const placeholders = assistantIds.map(() => '?').join(',');
    assistants = db
      .prepare(`SELECT id, full_name, job_title, avatar_color FROM employees WHERE id IN (${placeholders})`)
      .all(...assistantIds);
  }

  return {
    ...row,
    assistant_ids: assistantIds,
    assistants,
    transfer_history: safeParseArray(row.transfer_history_json),
    sla_state: slaState,
    response_breached: firstRespMs > responseDueMs,
    resolve_minutes_remaining: isClosed ? 0 : Math.round((resolveDueMs - now) / 60_000),
  };
}

function loadTicketRow(db, id) {
  return db
    .prepare(`
      SELECT t.*,
             d.name AS department_name,
             a.full_name AS assignee_name,
             a.avatar_color AS assignee_color,
             a.job_title AS assignee_job_title,
             s.full_name AS supervisor_name,
             c.full_name AS creator_name,
             (SELECT COUNT(*) FROM ticket_notes n WHERE n.ticket_id = t.id) AS notes_count,
             (SELECT COUNT(*) FROM task_reports r WHERE r.ticket_id = t.id) AS reports_count
      FROM tickets t
      LEFT JOIN departments d ON d.id = t.department_id
      LEFT JOIN employees a ON a.id = t.assignee_id
      LEFT JOIN employees s ON s.id = t.supervisor_id
      LEFT JOIN employees c ON c.id = t.created_by
      WHERE t.id = ?
    `)
    .get(id);
}

export function registerTicketRoutes(router) {
  router.get('/api/tickets', requireAuth, (ctx) => {
    const { status, field_status, priority, assignee_id, department_id, search, mine, completed_only, date_from, date_to } = ctx.query;
    const clauses = [];
    const params = [];

    if (mine === 'true') {
      clauses.push('(t.assignee_id = ? OR t.assistant_ids_json LIKE ?)');
      params.push(ctx.user.id, `%${ctx.user.id}%`);
    } else if (ctx.user.role === 'agent' && !ctx.user.permissions?.manage_tasks && !assignee_id) {
      clauses.push('(t.assignee_id = ? OR t.assistant_ids_json LIKE ? OR t.created_by = ?)');
      params.push(ctx.user.id, `%${ctx.user.id}%`, ctx.user.id);
    }

    if (completed_only === 'true') {
      clauses.push("t.status IN ('resolved', 'closed')");
    }
    if (date_from) {
      clauses.push('COALESCE(t.resolved_at, t.completed_at, t.updated_at) >= ?');
      params.push(`${String(date_from).slice(0, 10)}T00:00:00.000Z`);
    }
    if (date_to) {
      clauses.push('COALESCE(t.resolved_at, t.completed_at, t.updated_at) <= ?');
      params.push(`${String(date_to).slice(0, 10)}T23:59:59.999Z`);
    }
    if (status) {
      clauses.push('t.status = ?');
      params.push(status);
    }
    if (field_status) {
      clauses.push('t.field_status = ?');
      params.push(field_status);
    }
    if (priority) {
      clauses.push('t.priority = ?');
      params.push(priority);
    }
    if (assignee_id === 'unassigned') {
      clauses.push('t.assignee_id IS NULL');
    } else if (assignee_id) {
      clauses.push('(t.assignee_id = ? OR t.assistant_ids_json LIKE ?)');
      params.push(Number(assignee_id), `%${Number(assignee_id)}%`);
    }
    if (department_id) {
      clauses.push('t.department_id = ?');
      params.push(Number(department_id));
    }
    if (search) {
      clauses.push('(t.title LIKE ? OR t.ticket_number LIKE ? OR t.requester_name LIKE ? OR t.client_address LIKE ?)');
      const term = `%${search.trim()}%`;
      params.push(term, term, term, term);
    }

    const whereSql = clauses.length ? `WHERE ${clauses.join(' AND ')}` : '';
    const rows = ctx.db
      .prepare(`
        SELECT t.*,
               d.name AS department_name,
               a.full_name AS assignee_name,
               a.avatar_color AS assignee_color,
               s.full_name AS supervisor_name,
               c.full_name AS creator_name,
               (SELECT COUNT(*) FROM ticket_notes n WHERE n.ticket_id = t.id) AS notes_count,
               (SELECT COUNT(*) FROM task_reports r WHERE r.ticket_id = t.id) AS reports_count
        FROM tickets t
        LEFT JOIN departments d ON d.id = t.department_id
        LEFT JOIN employees a ON a.id = t.assignee_id
        LEFT JOIN employees s ON s.id = t.supervisor_id
        LEFT JOIN employees c ON c.id = t.created_by
        ${whereSql}
        ORDER BY
          CASE t.status WHEN 'open' THEN 1 WHEN 'in_progress' THEN 2 WHEN 'waiting' THEN 3 WHEN 'resolved' THEN 4 ELSE 5 END,
          CASE t.priority WHEN 'critical' THEN 1 WHEN 'high' THEN 2 WHEN 'medium' THEN 3 ELSE 4 END,
          t.created_at DESC
      `)
      .all(...params);

    sendJson(ctx.res, 200, { tickets: rows.map((r) => enrichTicket(ctx.db, r)) });
  });

  router.get('/api/tickets/:id', requireAuth, (ctx) => {
    const id = Number(ctx.params.id);
    const row = loadTicketRow(ctx.db, id);
    if (!row) throw new HttpError(404, 'المهمة غير موجودة');

    const notes = ctx.db
      .prepare(`
        SELECT n.*, e.full_name AS author_name, e.role AS author_role, e.avatar_color AS author_color
        FROM ticket_notes n
        LEFT JOIN employees e ON e.id = n.author_id
        WHERE n.ticket_id = ?
        ORDER BY n.created_at ASC
      `)
      .all(id);

    const reports = ctx.db
      .prepare(`
        SELECT r.*, e.full_name AS author_name, e.avatar_color AS author_color
        FROM task_reports r
        LEFT JOIN employees e ON e.id = r.author_id
        WHERE r.ticket_id = ?
        ORDER BY r.created_at DESC
      `)
      .all(id);

    const rejections = ctx.db
      .prepare(`
        SELECT tr.*, e.full_name AS employee_name
        FROM task_rejections tr
        LEFT JOIN employees e ON e.id = tr.employee_id
        WHERE tr.ticket_id = ?
        ORDER BY tr.created_at DESC
      `)
      .all(id);

    const subtaskRows = ctx.db
      .prepare(`
        SELECT st.*, e.full_name AS assignee_name, e.avatar_color AS assignee_color
        FROM ticket_subtasks st
        LEFT JOIN employees e ON e.id = st.assignee_id
        WHERE st.ticket_id = ?
        ORDER BY st.id ASC
      `)
      .all(id);

    const subtasks = subtaskRows.map((st) => {
      const items = safeParseArray(st.checklist_json);
      return {
        ...st,
        items,
        done_count: items.filter((i) => i && i.done).length,
        total_count: items.length,
      };
    });

    const locationLogs = hasPermission(ctx.user, 'view_task_routes')
      ? ctx.db
          .prepare(`
            SELECT l.*, e.full_name AS employee_name, e.avatar_color AS employee_color
            FROM task_location_logs l
            LEFT JOIN employees e ON e.id = l.employee_id
            WHERE l.ticket_id = ?
            ORDER BY l.recorded_at ASC
          `)
          .all(id)
      : [];

    sendJson(ctx.res, 200, {
      ticket: enrichTicket(ctx.db, row),
      notes: notes.map((n) => ({ ...n, is_internal: Boolean(n.is_internal) })),
      reports,
      rejections,
      subtasks,
      location_logs: locationLogs,
    });
  });

  router.get('/api/tickets/:id/location-logs', requireAuth, requirePermission('view_task_routes'), (ctx) => {
    const id = Number(ctx.params.id);
    const logs = ctx.db
      .prepare(`
        SELECT l.*, e.full_name AS employee_name, e.avatar_color AS employee_color
        FROM task_location_logs l
        LEFT JOIN employees e ON e.id = l.employee_id
        WHERE l.ticket_id = ?
        ORDER BY l.recorded_at ASC
      `)
      .all(id);
    sendJson(ctx.res, 200, { logs });
  });

  router.post('/api/tickets', requireAuth, requirePermission('manage_tasks'), async (ctx) => {
    const body = await readJsonBody(ctx.req);
    requireFields(body, ['title', 'description', 'requester_name']);

    const priority = ['low', 'medium', 'high', 'critical'].includes(body.priority)
      ? body.priority
      : 'medium';
    const createdAt = new Date();
    const sla = computeSlaDeadlines(priority, createdAt);
    const last = ctx.db.prepare('SELECT COALESCE(MAX(id), 0) AS max_id FROM tickets').get();
    const ticketNumber = `TK-${2041 + Number(last.max_id)}`;
    const assigneeId = body.assignee_id ? Number(body.assignee_id) : null;
    const leaderId = body.leader_id ? Number(body.leader_id) : assigneeId;
    const supervisorId = body.supervisor_id ? Number(body.supervisor_id) : ctx.user.id;
    const assistantIds = Array.isArray(body.assistant_ids)
      ? body.assistant_ids.map(Number).filter((n) => !Number.isNaN(n))
      : [];
    const expectedMinutes = Math.max(10, Math.min(2400, Number(body.expected_minutes || 60)));

    const info = ctx.db
      .prepare(`
        INSERT INTO tickets
          (ticket_number, title, description, category, priority, status, field_status,
           requester_name, requester_contact, client_address, client_lat, client_lng,
           department_id, supervisor_id, assignee_id, leader_id, assistant_ids_json, expected_minutes,
           created_by, sla_response_due_at, sla_resolve_due_at, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, 'open', 'assigned', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      `)
      .run(
        ticketNumber,
        String(body.title).trim(),
        String(body.description).trim(),
        String(body.category || 'دعم تقني').trim(),
        priority,
        String(body.requester_name).trim(),
        String(body.requester_contact || '').trim(),
        String(body.client_address || '').trim(),
        body.client_lat === null ? null : (body.client_lat !== undefined ? Number(body.client_lat) : null),
        body.client_lng === null ? null : (body.client_lng !== undefined ? Number(body.client_lng) : null),
        body.department_id ? Number(body.department_id) : ctx.user.department_id,
        supervisorId,
        assigneeId,
        leaderId,
        JSON.stringify(assistantIds),
        expectedMinutes,
        ctx.user.id,
        sla.slaResponseDueAt,
        sla.slaResolveDueAt,
        createdAt.toISOString(),
        createdAt.toISOString()
      );

    const newId = Number(info.lastInsertRowid);
    if (Array.isArray(body.subtasks)) {
      const insertSub = ctx.db.prepare(`
        INSERT INTO ticket_subtasks (ticket_id, assignee_id, title, checklist_json, created_by, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
      `);
      for (const st of body.subtasks) {
        if (!st || !String(st.title || '').trim()) continue;
        const rawItems = Array.isArray(st.items) ? st.items : [];
        const items = rawItems
          .map((item, idx) => {
            const text = typeof item === 'string' ? item.trim() : String(item?.text || '').trim();
            if (!text) return null;
            return { id: idx + 1, text, done: false, done_at: null };
          })
          .filter(Boolean);
        insertSub.run(
          newId,
          st.assignee_id ? Number(st.assignee_id) : null,
          String(st.title).trim(),
          JSON.stringify(items),
          ctx.user.id,
          createdAt.toISOString(),
          createdAt.toISOString()
        );
      }
    }
    if (assigneeId && assigneeId !== ctx.user.id) {
      createNotification(ctx.db, {
        employeeId: assigneeId,
        title: `مهمة جديدة مسندة إليك (${ticketNumber})`,
        body: String(body.title).trim(),
        kind: priority === 'critical' ? 'sla' : 'ticket',
        referenceId: newId,
      });
    }
    for (const aid of assistantIds) {
      if (aid !== ctx.user.id) {
        createNotification(ctx.db, {
          employeeId: aid,
          title: `تم تكليفك كفني مساعد (${ticketNumber})`,
          body: String(body.title).trim(),
          kind: 'ticket',
          referenceId: newId,
        });
      }
    }

    sendJson(ctx.res, 201, { ticket: enrichTicket(ctx.db, loadTicketRow(ctx.db, newId)) });
  });

  router.patch('/api/tickets/:id', requireAuth, async (ctx) => {
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM tickets WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'المهمة غير موجودة');

    const body = await readJsonBody(ctx.req);
    const updates = [];
    const params = [];
    const now = nowIso();

    if (body.title !== undefined) {
      updates.push('title = ?');
      params.push(String(body.title).trim());
    }
    if (body.description !== undefined) {
      updates.push('description = ?');
      params.push(String(body.description).trim());
    }
    if (body.category !== undefined) {
      updates.push('category = ?');
      params.push(String(body.category).trim());
    }
    if (body.requester_name !== undefined) {
      updates.push('requester_name = ?');
      params.push(String(body.requester_name).trim());
    }
    if (body.requester_contact !== undefined) {
      updates.push('requester_contact = ?');
      params.push(String(body.requester_contact).trim());
    }
    if (body.client_address !== undefined) {
      updates.push('client_address = ?');
      params.push(String(body.client_address).trim());
    }
    if (body.client_lat !== undefined) {
      updates.push('client_lat = ?');
      params.push(body.client_lat === null ? null : Number(body.client_lat));
    }
    if (body.client_lng !== undefined) {
      updates.push('client_lng = ?');
      params.push(body.client_lng === null ? null : Number(body.client_lng));
    }
    if (body.priority !== undefined) {
      if (!['low', 'medium', 'high', 'critical'].includes(body.priority)) {
        throw new HttpError(400, 'الأولوية غير صالحة');
      }
      updates.push('priority = ?');
      params.push(body.priority);
    }
    if (body.supervisor_id !== undefined) {
      updates.push('supervisor_id = ?');
      params.push(body.supervisor_id ? Number(body.supervisor_id) : null);
    }
    if (body.assistant_ids !== undefined && Array.isArray(body.assistant_ids)) {
      const nextPrimary = body.assignee_id !== undefined ? (body.assignee_id ? Number(body.assignee_id) : null) : existing.assignee_id;
      const cleanAssistants = [...new Set(body.assistant_ids.map(Number).filter((n) => !Number.isNaN(n) && n !== nextPrimary))];
      updates.push('assistant_ids_json = ?');
      params.push(JSON.stringify(cleanAssistants));
    }
    if (body.status !== undefined) {
      if (!['open', 'in_progress', 'waiting', 'resolved', 'closed'].includes(body.status)) {
        throw new HttpError(400, 'حالة التذكرة غير صالحة');
      }
      updates.push('status = ?');
      params.push(body.status);
      if (body.status === 'in_progress' && !existing.first_responded_at) {
        updates.push('first_responded_at = ?');
        params.push(now);
      }
      if ((body.status === 'resolved' || body.status === 'closed') && !existing.resolved_at) {
        updates.push('resolved_at = ?');
        params.push(now);
      }
    }
    if (body.assignee_id !== undefined) {
      const nextAssignee = body.assignee_id ? Number(body.assignee_id) : null;
      updates.push('assignee_id = ?');
      params.push(nextAssignee);
      if (nextAssignee && nextAssignee !== existing.assignee_id && nextAssignee !== ctx.user.id) {
        createNotification(ctx.db, {
          employeeId: nextAssignee,
          title: `تم إسناد المهمة ${existing.ticket_number} إليك`,
          body: existing.title,
          kind: 'ticket',
          referenceId: id,
        });
      }
    }

    if (updates.length === 0) throw new HttpError(400, 'لا توجد تغييرات لحفظها');

    updates.push('updated_at = ?');
    params.push(now, id);
    ctx.db.prepare(`UPDATE tickets SET ${updates.join(', ')} WHERE id = ?`).run(...params);

    sendJson(ctx.res, 200, { ticket: enrichTicket(ctx.db, loadTicketRow(ctx.db, id)) });
  });

  // Field lifecycle status update (accept, reject with reason, started_trip, arrived, work_started, paused_later, completed, departed)
  router.post('/api/tickets/:id/field-status', requireAuth, async (ctx) => {
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM tickets WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'المهمة غير موجودة');

    const body = await readJsonBody(ctx.req);
    requireFields(body, ['field_status']);
    const nextStatus = String(body.field_status);
    if (!VALID_FIELD_STATUSES.includes(nextStatus)) {
      throw new HttpError(400, 'حالة العمل الميداني غير صالحة');
    }

    const now = nowIso();
    const updates = ['field_status = ?', 'updated_at = ?'];
    const params = [nextStatus, now];

    if (nextStatus === 'rejected') {
      const reason = String(body.rejection_reason || '').trim();
      if (!reason) {
        throw new HttpError(400, 'يجب ذكر سبب رفض المهمة ليظهر للمشرف والتقييم');
      }
      updates.push('rejection_reason = ?', 'rejected_at = ?', "status = 'open'", 'assignee_id = NULL');
      params.push(reason, now);

      ctx.db
        .prepare(`
          INSERT INTO task_rejections (ticket_id, employee_id, supervisor_id, reason, created_at)
          VALUES (?, ?, ?, ?, ?)
        `)
        .run(id, ctx.user.id, existing.supervisor_id || null, reason, now);

      if (existing.supervisor_id) {
        createNotification(ctx.db, {
          employeeId: existing.supervisor_id,
          title: `تم رفض المهمة ${existing.ticket_number} — ${ctx.user.full_name}`,
          body: `السبب: ${reason}`,
          kind: 'evaluation',
          referenceId: id,
        });
      }
    } else if (nextStatus === 'accepted') {
      updates.push("status = 'in_progress'");
      if (!existing.first_responded_at) {
        updates.push('first_responded_at = ?');
        params.push(now);
      }
      if (!existing.assignee_id) {
        updates.push('assignee_id = ?');
        params.push(ctx.user.id);
      }
    } else if (nextStatus === 'started_trip') {
      updates.push("status = 'in_progress'", 'started_trip_at = ?');
      params.push(now);
    } else if (nextStatus === 'arrived') {
      updates.push('arrived_at = ?');
      params.push(now);
    } else if (nextStatus === 'work_started') {
      updates.push("status = 'in_progress'", 'work_started_at = ?');
      params.push(now);
    } else if (nextStatus === 'paused_later') {
      updates.push("status = 'waiting'");
    } else if (nextStatus === 'completed') {
      updates.push("status = 'resolved'", 'completed_at = ?', 'resolved_at = ?');
      params.push(now, now);
      if (existing.supervisor_id) {
        createNotification(ctx.db, {
          employeeId: existing.supervisor_id,
          title: `تم إنهاء المهمة ${existing.ticket_number}`,
          body: `أنهى ${ctx.user.full_name} العمل على "${existing.title}"`,
          kind: 'ticket',
          referenceId: id,
        });
      }
    } else if (nextStatus === 'departed') {
      updates.push("status = 'resolved'", 'departed_at = ?');
      params.push(now);
      if (!existing.resolved_at) {
        updates.push('resolved_at = ?');
        params.push(now);
      }
    } else if (nextStatus === 'returning_to_company') {
      updates.push('returning_started_at = ?', 'returned_to_company_at = NULL');
      params.push(now);
      const rawEta = body.return_eta_minutes;
      if (rawEta !== undefined && rawEta !== null && rawEta !== '') {
        const eta = Math.round(Number(rawEta));
        if (Number.isFinite(eta) && eta > 0 && eta <= 600) {
          updates.push('return_eta_minutes = ?');
          params.push(eta);
        }
      }
      if (!existing.departed_at) {
        updates.push('departed_at = ?');
        params.push(now);
      }
    } else if (nextStatus === 'returned_to_company') {
      updates.push('returned_to_company_at = ?', 'return_eta_minutes = 0');
      params.push(now);
    }

    params.push(id);
    ctx.db.prepare(`UPDATE tickets SET ${updates.join(', ')} WHERE id = ?`).run(...params);

    // Record exact movement checkpoint ONLY on task transition events (no background polling)
    const checkpointEvents = [
      'started_trip',
      'arrived',
      'work_started',
      'paused_later',
      'completed',
      'departed',
      'returning_to_company',
      'returned_to_company',
    ];
    if (checkpointEvents.includes(nextStatus) && body.lat !== undefined && body.lng !== undefined) {
      const pLat = Number(body.lat);
      const pLng = Number(body.lng);
      if (isValidCoord(pLat, pLng)) {
        const accuracy = body.accuracy_meters !== undefined ? Number(body.accuracy_meters) : null;
        const distToClient =
          existing.client_lat !== null && existing.client_lat !== undefined &&
          existing.client_lng !== null && existing.client_lng !== undefined
            ? haversineMeters(pLat, pLng, Number(existing.client_lat), Number(existing.client_lng))
            : null;
        ctx.db
          .prepare(`
            INSERT INTO task_location_logs
              (ticket_id, employee_id, event_type, lat, lng, accuracy_meters, distance_to_client_meters, recorded_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
          `)
          .run(id, ctx.user.id, nextStatus, pLat, pLng, accuracy, distToClient, now);
        ctx.db
          .prepare('UPDATE employees SET current_lat = ?, current_lng = ?, location_updated_at = ? WHERE id = ?')
          .run(pLat, pLng, now, ctx.user.id);
      }
    }

    sendJson(ctx.res, 200, { ticket: enrichTicket(ctx.db, loadTicketRow(ctx.db, id)) });
  });

  // Transfer task to another technician
  router.post('/api/tickets/:id/transfer', requireAuth, requirePermission('manage_tasks'), async (ctx) => {
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM tickets WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'المهمة غير موجودة');

    const body = await readJsonBody(ctx.req);
    requireFields(body, ['to_employee_id']);
    const toId = Number(body.to_employee_id);
    const target = ctx.db.prepare('SELECT id, full_name FROM employees WHERE id = ?').get(toId);
    if (!target) throw new HttpError(404, 'الفني المستهدف غير موجود');

    const prevEmp = existing.assignee_id
      ? ctx.db.prepare('SELECT full_name FROM employees WHERE id = ?').get(existing.assignee_id)
      : null;

    const history = safeParseArray(existing.transfer_history_json);
    const now = nowIso();
    history.push({
      from: prevEmp?.full_name || 'غير مسندة',
      to: target.full_name,
      by: ctx.user.full_name,
      reason: String(body.reason || 'إعادة توزيع المهام').trim(),
      at: now,
    });

    ctx.db
      .prepare(`
        UPDATE tickets
        SET assignee_id = ?, field_status = 'assigned', transfer_history_json = ?, updated_at = ?
        WHERE id = ?
      `)
      .run(toId, JSON.stringify(history), now, id);

    createNotification(ctx.db, {
      employeeId: toId,
      title: `تم تحويل المهمة ${existing.ticket_number} إليك`,
      body: `${existing.title} — ${body.reason || 'بواسطة المشرف'}`,
      kind: 'ticket',
      referenceId: id,
    });

    sendJson(ctx.res, 200, { ticket: enrichTicket(ctx.db, loadTicketRow(ctx.db, id)) });
  });

  // Update assistant technicians on a task
  router.put('/api/tickets/:id/assistants', requireAuth, requirePermission('manage_tasks'), async (ctx) => {
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM tickets WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'المهمة غير موجودة');

    const body = await readJsonBody(ctx.req);
    const assistantIds = Array.isArray(body.assistant_ids)
      ? [...new Set(body.assistant_ids.map(Number).filter((n) => !Number.isNaN(n) && n !== existing.assignee_id))]
      : [];

    const prev = safeParseArray(existing.assistant_ids_json);
    ctx.db
      .prepare('UPDATE tickets SET assistant_ids_json = ?, updated_at = ? WHERE id = ?')
      .run(JSON.stringify(assistantIds), nowIso(), id);

    for (const aid of assistantIds) {
      if (!prev.includes(aid) && aid !== ctx.user.id) {
        createNotification(ctx.db, {
          employeeId: aid,
          title: `تم إرسالك للمساعدة في ${existing.ticket_number}`,
          body: existing.title,
          kind: 'ticket',
          referenceId: id,
        });
      }
    }

    sendJson(ctx.res, 200, { ticket: enrichTicket(ctx.db, loadTicketRow(ctx.db, id)) });
  });

  // Submit task report
  router.post('/api/tickets/:id/reports', requireAuth, async (ctx) => {
    const id = Number(ctx.params.id);
    const ticket = ctx.db.prepare('SELECT * FROM tickets WHERE id = ?').get(id);
    if (!ticket) throw new HttpError(404, 'المهمة غير موجودة');

    const body = await readJsonBody(ctx.req);
    requireFields(body, ['summary']);
    const now = nowIso();

    const reportStage = body.report_stage === 'in_progress' ? 'in_progress' : 'final';

    const info = ctx.db
      .prepare(`
        INSERT INTO task_reports
          (ticket_id, author_id, report_stage, summary, parts_used, recommendations, duration_minutes, client_status, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      `)
      .run(
        id,
        ctx.user.id,
        reportStage,
        String(body.summary).trim(),
        String(body.parts_used || '').trim(),
        String(body.recommendations || '').trim(),
        Math.max(0, Math.round(Number(body.duration_minutes || 0))),
        String(body.client_status || 'مكتمل').trim(),
        now
      );

    if (ticket.supervisor_id && ticket.supervisor_id !== ctx.user.id) {
      createNotification(ctx.db, {
        employeeId: ticket.supervisor_id,
        title: `تقرير مهمة جديد (${ticket.ticket_number})`,
        body: `قدّمه ${ctx.user.full_name}`,
        kind: 'ticket',
        referenceId: id,
      });
    }

    const report = ctx.db
      .prepare(`
        SELECT r.*, e.full_name AS author_name, e.avatar_color AS author_color
        FROM task_reports r
        LEFT JOIN employees e ON e.id = r.author_id
        WHERE r.id = ?
      `)
      .get(Number(info.lastInsertRowid));

    sendJson(ctx.res, 201, { report });
  });

  router.post('/api/tickets/:id/notes', requireAuth, async (ctx) => {
    const id = Number(ctx.params.id);
    const ticket = ctx.db.prepare('SELECT * FROM tickets WHERE id = ?').get(id);
    if (!ticket) throw new HttpError(404, 'التذكرة غير موجودة');

    const body = await readJsonBody(ctx.req);
    requireFields(body, ['content']);
    const now = nowIso();
    const isInternal = body.is_internal === undefined ? 1 : body.is_internal ? 1 : 0;

    const info = ctx.db
      .prepare(`
        INSERT INTO ticket_notes (ticket_id, author_id, content, is_internal, created_at)
        VALUES (?, ?, ?, ?, ?)
      `)
      .run(id, ctx.user.id, String(body.content).trim(), isInternal, now);

    if (!ticket.first_responded_at) {
      ctx.db
        .prepare('UPDATE tickets SET first_responded_at = ?, updated_at = ? WHERE id = ?')
        .run(now, now, id);
    } else {
      ctx.db.prepare('UPDATE tickets SET updated_at = ? WHERE id = ?').run(now, id);
    }

    if (ticket.assignee_id && ticket.assignee_id !== ctx.user.id) {
      createNotification(ctx.db, {
        employeeId: ticket.assignee_id,
        title: `ملاحظة جديدة على ${ticket.ticket_number}`,
        body: `${ctx.user.full_name}: ${String(body.content).trim().slice(0, 80)}`,
        kind: 'ticket',
        referenceId: id,
      });
    }

    const note = ctx.db
      .prepare(`
        SELECT n.*, e.full_name AS author_name, e.role AS author_role, e.avatar_color AS author_color
        FROM ticket_notes n
        LEFT JOIN employees e ON e.id = n.author_id
        WHERE n.id = ?
      `)
      .get(Number(info.lastInsertRowid));

    sendJson(ctx.res, 201, { note: { ...note, is_internal: Boolean(note.is_internal) } });
  });

  // Per-technician subtasks with checklist points
  router.post('/api/tickets/:id/subtasks', requireAuth, async (ctx) => {
    const ticketId = Number(ctx.params.id);
    const ticket = ctx.db.prepare('SELECT id, ticket_number FROM tickets WHERE id = ?').get(ticketId);
    if (!ticket) throw new HttpError(404, 'المهمة غير موجودة');

    const body = await readJsonBody(ctx.req);
    requireFields(body, ['title']);

    const assigneeId = body.assignee_id ? Number(body.assignee_id) : null;
    const rawItems = Array.isArray(body.items) ? body.items : [];
    const items = rawItems
      .map((item, idx) => {
        const text = typeof item === 'string' ? item.trim() : String(item?.text || '').trim();
        if (!text) return null;
        return {
          id: idx + 1,
          text,
          done: typeof item === 'object' ? Boolean(item?.done) : false,
          done_at: null,
        };
      })
      .filter(Boolean);

    const now = nowIso();
    const info = ctx.db
      .prepare(`
        INSERT INTO ticket_subtasks (ticket_id, assignee_id, title, checklist_json, created_by, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
      `)
      .run(ticketId, assigneeId, String(body.title).trim(), JSON.stringify(items), ctx.user.id, now, now);

    if (assigneeId && assigneeId !== ctx.user.id) {
      createNotification(ctx.db, {
        employeeId: assigneeId,
        title: `مهمة فرعية مخصصة لك (${ticket.ticket_number})`,
        body: String(body.title).trim(),
        kind: 'ticket',
        referenceId: ticketId,
      });
    }

    const row = ctx.db
      .prepare(`
        SELECT st.*, e.full_name AS assignee_name, e.avatar_color AS assignee_color
        FROM ticket_subtasks st
        LEFT JOIN employees e ON e.id = st.assignee_id
        WHERE st.id = ?
      `)
      .get(Number(info.lastInsertRowid));

    sendJson(ctx.res, 201, {
      subtask: {
        ...row,
        items,
        done_count: items.filter((i) => i.done).length,
        total_count: items.length,
      },
    });
  });

  router.patch('/api/tickets/:id/subtasks/:subtaskId', requireAuth, async (ctx) => {
    const ticketId = Number(ctx.params.id);
    const subtaskId = Number(ctx.params.subtaskId);
    const existing = ctx.db
      .prepare('SELECT * FROM ticket_subtasks WHERE id = ? AND ticket_id = ?')
      .get(subtaskId, ticketId);
    if (!existing) throw new HttpError(404, 'المهمة الفرعية غير موجودة');

    const body = await readJsonBody(ctx.req);
    const now = nowIso();
    let title = existing.title;
    let assigneeId = existing.assignee_id;
    let items = safeParseArray(existing.checklist_json);

    if (body.title !== undefined && String(body.title).trim()) {
      title = String(body.title).trim();
    }
    if (body.assignee_id !== undefined) {
      assigneeId = body.assignee_id ? Number(body.assignee_id) : null;
    }
    if (body.add_item !== undefined && String(body.add_item).trim()) {
      const nextId = items.reduce((m, it) => Math.max(m, Number(it?.id || 0)), 0) + 1;
      items.push({
        id: nextId,
        text: String(body.add_item).trim(),
        done: false,
        done_at: null,
      });
    }
    if (body.toggle_item_id !== undefined) {
      const targetId = Number(body.toggle_item_id);
      items = items.map((it) => {
        if (Number(it.id) !== targetId) return it;
        const nextDone = body.done !== undefined ? Boolean(body.done) : !it.done;
        return { ...it, done: nextDone, done_at: nextDone ? now : null };
      });
    }
    if (body.select_all !== undefined) {
      const markAll = Boolean(body.select_all);
      items = items.map((it) => ({
        ...it,
        done: markAll,
        done_at: markAll ? (it.done_at || now) : null,
      }));
    }

    ctx.db
      .prepare(`
        UPDATE ticket_subtasks
        SET title = ?, assignee_id = ?, checklist_json = ?, updated_at = ?
        WHERE id = ?
      `)
      .run(title, assigneeId, JSON.stringify(items), now, subtaskId);

    const row = ctx.db
      .prepare(`
        SELECT st.*, e.full_name AS assignee_name, e.avatar_color AS assignee_color
        FROM ticket_subtasks st
        LEFT JOIN employees e ON e.id = st.assignee_id
        WHERE st.id = ?
      `)
      .get(subtaskId);

    sendJson(ctx.res, 200, {
      subtask: {
        ...row,
        items,
        done_count: items.filter((i) => i.done).length,
        total_count: items.length,
      },
    });
  });

  router.delete('/api/tickets/:id/subtasks/:subtaskId', requireAuth, requirePermission('manage_tasks'), (ctx) => {
    const ticketId = Number(ctx.params.id);
    const subtaskId = Number(ctx.params.subtaskId);
    const existing = ctx.db
      .prepare('SELECT id FROM ticket_subtasks WHERE id = ? AND ticket_id = ?')
      .get(subtaskId, ticketId);
    if (!existing) throw new HttpError(404, 'المهمة الفرعية غير موجودة');

    ctx.db.prepare('DELETE FROM ticket_subtasks WHERE id = ?').run(subtaskId);
    sendJson(ctx.res, 200, { deleted: true, id: subtaskId });
  });

  // Multi-visit tracking for tasks completed later today or on another day
  router.get('/api/tickets/:id/visits', requireAuth, (ctx) => {
    const ticketId = Number(ctx.params.id);
    const visits = ctx.db
      .prepare(`
        SELECT v.*, e.full_name AS employee_name, e.avatar_color
        FROM task_visits v
        LEFT JOIN employees e ON e.id = v.employee_id
        WHERE v.ticket_id = ?
        ORDER BY v.visit_number ASC, v.id ASC
      `)
      .all(ticketId);
    const totalMinutes = visits.reduce((s, v) => s + Number(v.duration_minutes || 0), 0);
    sendJson(ctx.res, 200, { visits, total_minutes: totalMinutes });
  });

  router.post('/api/tickets/:id/visits', requireAuth, async (ctx) => {
    const ticketId = Number(ctx.params.id);
    const ticket = ctx.db.prepare('SELECT * FROM tickets WHERE id = ?').get(ticketId);
    if (!ticket) throw new HttpError(404, 'المهمة غير موجودة');

    const body = await readJsonBody(ctx.req);
    const action = String(body.action || 'start_visit'); // start_visit | continue_later | complete_final
    const now = new Date().toISOString();
    const postponeReason = String(body.postpone_reason || '').trim();
    const nextVisitAt = String(body.next_visit_at || '').trim();
    const durationMin = Math.max(0, Number(body.duration_minutes || 0));

    const lastVisit = ctx.db
      .prepare('SELECT * FROM task_visits WHERE ticket_id = ? ORDER BY visit_number DESC, id DESC LIMIT 1')
      .get(ticketId);

    if (action === 'start_visit') {
      const nextNum = lastVisit ? Number(lastVisit.visit_number) + 1 : 1;
      const info = ctx.db
        .prepare(`
          INSERT INTO task_visits
            (ticket_id, employee_id, visit_number, started_trip_at, work_started_at, outcome, created_at)
          VALUES (?, ?, ?, ?, ?, 'active', ?)
        `)
        .run(ticketId, ctx.user.id, nextNum, now, now, now);

      ctx.db
        .prepare("UPDATE tickets SET status = 'in_progress', field_status = 'work_started', visits_count = ?, next_visit_at = '', updated_at = ? WHERE id = ?")
        .run(nextNum, now, ticketId);

      const visit = ctx.db.prepare('SELECT * FROM task_visits WHERE id = ?').get(Number(info.lastInsertRowid));
      sendJson(ctx.res, 201, { visit, message: `تم بدء الزيارة رقم #${nextNum}` });
      return;
    }

    const isFinal = action === 'complete_final';
    const outcome = isFinal ? 'completed' : 'continue_later';

    let visitId;
    if (lastVisit && lastVisit.outcome === 'active') {
      const startRef = lastVisit.work_started_at || lastVisit.created_at;
      const computedMin = durationMin > 0
        ? durationMin
        : Math.max(1, Math.round((new Date(now).getTime() - new Date(startRef).getTime()) / 60_000));
      ctx.db
        .prepare(`
          UPDATE task_visits
          SET completed_at = ?, departed_at = ?, duration_minutes = ?, outcome = ?, postpone_reason = ?, next_visit_at = ?
          WHERE id = ?
        `)
        .run(now, now, computedMin, outcome, postponeReason, nextVisitAt, lastVisit.id);
      visitId = lastVisit.id;
    } else {
      const nextNum = lastVisit ? Number(lastVisit.visit_number) + 1 : 1;
      const info = ctx.db
        .prepare(`
          INSERT INTO task_visits
            (ticket_id, employee_id, visit_number, started_trip_at, work_started_at, completed_at, departed_at, duration_minutes, outcome, postpone_reason, next_visit_at, created_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        `)
        .run(ticketId, ctx.user.id, nextNum, now, now, now, now, durationMin || 30, outcome, postponeReason, nextVisitAt, now);
      visitId = Number(info.lastInsertRowid);
      ctx.db.prepare('UPDATE tickets SET visits_count = ? WHERE id = ?').run(nextNum, ticketId);
    }

    const countRow = ctx.db.prepare('SELECT COUNT(*) AS cnt FROM task_visits WHERE ticket_id = ?').get(ticketId);
    const visitsCount = Number(countRow?.cnt || 1);

    if (isFinal) {
      ctx.db
        .prepare("UPDATE tickets SET status = 'resolved', field_status = 'completed', completed_at = ?, resolved_at = ?, visits_count = ?, next_visit_at = '', updated_at = ? WHERE id = ?")
        .run(now, now, visitsCount, now, ticketId);
    } else {
      ctx.db
        .prepare("UPDATE tickets SET status = 'waiting', field_status = 'departed', visits_count = ?, next_visit_at = ?, updated_at = ? WHERE id = ?")
        .run(visitsCount, nextVisitAt, now, ticketId);
      if (ticket.supervisor_id && ticket.supervisor_id !== ctx.user.id) {
        createNotification(ctx.db, {
          employeeId: ticket.supervisor_id,
          title: `استكمال مهمة لاحقاً (${ticket.ticket_number})`,
          body: `${ctx.user.full_name} أنهى الزيارة #${visitsCount}${nextVisitAt ? ` • الموعد القادم: ${nextVisitAt}` : ''}${postponeReason ? ` — ${postponeReason}` : ''}`,
          kind: 'ticket',
          referenceId: ticketId,
        });
      }
    }

    const visit = ctx.db.prepare('SELECT * FROM task_visits WHERE id = ?').get(visitId);
    sendJson(ctx.res, 200, {
      visit,
      visits_count: visitsCount,
      message: isFinal ? 'تم إنهاء المهمة نهائياً وإغلاق الزيارة' : 'تم تسجيل الزيارة ووضع المهمة بانتظار الاستكمال',
    });
  });
}
