import { createNotification } from '../db/database.js';
import { requireAuth, requirePermission, requireRoles } from '../middleware/auth.js';
import { haversineKm } from '../utils/geo.js';
import { readJsonBody, sendJson } from '../utils/http.js';
import { loadUiSettings, saveUiSettings } from '../utils/ui_settings.js';

export function registerFieldRoutes(router) {
  router.get('/api/settings/ui', requireAuth, (ctx) => {
    sendJson(ctx.res, 200, { settings: loadUiSettings(ctx.db) });
  });

  router.put('/api/settings/ui', requireAuth, requireRoles('admin'), async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const updated = saveUiSettings(ctx.db, body.settings || body);
    sendJson(ctx.res, 200, { settings: updated, message: 'تم حفظ إعدادات واجهة البرنامج بنجاح' });
  });

  router.get('/api/map/overview', requireAuth, (ctx) => {
    const maxKm = Number(ctx.query.radius_km || 3);

    const zone = ctx.db
      .prepare('SELECT * FROM geofence_zones WHERE is_active = 1 ORDER BY id ASC LIMIT 1')
      .get();

    const technicians = ctx.db
      .prepare(`
        SELECT e.id, e.full_name, e.role, e.job_title, e.avatar_color, e.status,
               e.current_lat, e.current_lng, e.location_updated_at,
               d.name AS department_name,
               (SELECT COUNT(*) FROM tickets t WHERE t.assignee_id = e.id AND t.status NOT IN ('resolved', 'closed')) AS active_tasks
        FROM employees e
        LEFT JOIN departments d ON d.id = e.department_id
        WHERE e.status != 'inactive' AND e.current_lat IS NOT NULL AND e.current_lng IS NOT NULL
      `)
      .all();

    const tasks = ctx.db
      .prepare(`
        SELECT t.id, t.ticket_number, t.title, t.priority, t.status, t.field_status,
               t.client_address, t.client_lat, t.client_lng, t.assignee_id,
               a.full_name AS assignee_name
        FROM tickets t
        LEFT JOIN employees a ON a.id = t.assignee_id
        WHERE t.status NOT IN ('closed') AND t.client_lat IS NOT NULL AND t.client_lng IS NOT NULL
      `)
      .all();

    // Smart reminder: detect unassigned tasks near ANY employee (even idle or on_leave)
    const nearbyAlerts = [];
    for (const task of tasks) {
      if (task.assignee_id || task.status === 'resolved' || task.status === 'closed') continue;
      for (const tech of technicians) {
        if (tech.role === 'client') continue;
        const dist = haversineKm(tech.current_lat, tech.current_lng, task.client_lat, task.client_lng);
        if (dist <= maxKm) {
          const isOnLeave = tech.status === 'on_leave';
          const isBusy = Number(tech.active_tasks || 0) > 0;
          nearbyAlerts.push({
            ticket_id: task.id,
            ticket_number: task.ticket_number,
            ticket_title: task.title,
            technician_id: tech.id,
            technician_name: tech.full_name,
            availability_status: isOnLeave ? 'on_leave' : (isBusy ? 'busy' : 'available'),
            availability_label: isOnLeave ? 'في إجازة' : (isBusy ? 'في مهمة' : 'متاح'),
            distance_km: dist,
            priority: task.priority,
          });
        }
      }
    }

    nearbyAlerts.sort((a, b) => a.distance_km - b.distance_km);

    sendJson(ctx.res, 200, {
      zone: zone || null,
      technicians,
      tasks,
      nearbyAlerts,
    });
  });

  // Notify managers about ANY user near an unassigned task (including idle or on_leave), deduped for 2h
  router.post('/api/map/scan-nearby', requireAuth, async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const maxKm = Number(body.radius_km || 3);
    const now = new Date();
    const twoHoursAgo = new Date(now.getTime() - 2 * 60 * 60_000).toISOString();

    const employees = ctx.db
      .prepare(`
        SELECT e.id, e.full_name, e.role, e.status, e.current_lat, e.current_lng,
               (SELECT COUNT(*) FROM tickets t WHERE t.assignee_id = e.id AND t.status NOT IN ('resolved', 'closed')) AS active_tasks
        FROM employees e
        WHERE e.role != 'client' AND e.status != 'inactive'
          AND e.current_lat IS NOT NULL AND e.current_lng IS NOT NULL
      `)
      .all();

    const openTasks = ctx.db
      .prepare(`
        SELECT id, ticket_number, title, priority, client_lat, client_lng
        FROM tickets
        WHERE assignee_id IS NULL AND status NOT IN ('resolved', 'closed')
          AND client_lat IS NOT NULL AND client_lng IS NOT NULL
      `)
      .all();

    const managers = ctx.db
      .prepare("SELECT id FROM employees WHERE role IN ('admin', 'supervisor') AND status != 'inactive'")
      .all();

    let notifiedCount = 0;
    for (const task of openTasks) {
      for (const emp of employees) {
        const dist = haversineKm(emp.current_lat, emp.current_lng, task.client_lat, task.client_lng);
        if (dist > maxKm) continue;
        const recent = ctx.db
          .prepare('SELECT id FROM nearby_alert_logs WHERE ticket_id = ? AND employee_id = ? AND notified_at >= ? LIMIT 1')
          .get(task.id, emp.id, twoHoursAgo);
        if (recent) continue;

        ctx.db
          .prepare('INSERT INTO nearby_alert_logs (ticket_id, employee_id, distance_km, notified_at) VALUES (?, ?, ?, ?)')
          .run(task.id, emp.id, dist, now.toISOString());

        const label = emp.status === 'on_leave'
          ? 'في إجازة'
          : (Number(emp.active_tasks || 0) > 0 ? 'في مهمة' : 'متاح');

        for (const mgr of managers) {
          createNotification(ctx.db, {
            employeeId: mgr.id,
            title: `تنبيه قرب: ${emp.full_name} (${label})`,
            body: `على بُعد ${dist} كم من المهمة ${task.ticket_number}: ${task.title}`,
            kind: 'nearby',
            referenceId: task.id,
          });
        }
        notifiedCount += 1;
      }
    }

    sendJson(ctx.res, 200, {
      scanned: employees.length,
      tasksChecked: openTasks.length,
      notifiedCount,
      message: notifiedCount > 0
        ? `تم إرسال ${notifiedCount} تنبيه قرب للمديرين بنجاح`
        : 'لا توجد حالات قرب جديدة تحتاج إرسال تنبيه',
    });
  });

  router.get('/api/evaluations', requireAuth, requirePermission('view_evaluations'), (ctx) => {
    const technicians = ctx.db
      .prepare(`
        SELECT e.id, e.full_name, e.job_title, e.avatar_color, d.name AS department_name,
               (SELECT COUNT(*) FROM tickets t WHERE t.assignee_id = e.id AND t.status IN ('resolved', 'closed')) AS completed_count,
               (SELECT COUNT(*) FROM tickets t WHERE t.assignee_id = e.id AND t.status NOT IN ('resolved', 'closed')) AS active_count,
               (SELECT COUNT(*) FROM task_rejections tr WHERE tr.employee_id = e.id) AS rejection_count,
               (SELECT COUNT(*) FROM task_reports r WHERE r.author_id = e.id) AS report_count
        FROM employees e
        LEFT JOIN departments d ON d.id = e.department_id
        WHERE e.role IN ('agent', 'supervisor')
        ORDER BY completed_count DESC, rejection_count ASC
      `)
      .all();

    const evaluations = technicians.map((t) => {
      const completed = Number(t.completed_count || 0);
      const rejected = Number(t.rejection_count || 0);
      const reports = Number(t.report_count || 0);
      const totalDecisions = completed + Number(t.active_count || 0) + rejected;
      const baseScore = totalDecisions === 0
        ? 85
        : Math.round(((completed * 1.2 + Number(t.active_count || 0) * 0.7 + reports * 0.5) / (totalDecisions + 0.5)) * 100 - rejected * 10);
      const score = Math.max(0, Math.min(100, baseScore));

      const rejections = ctx.db
        .prepare(`
          SELECT tr.id, tr.reason, tr.created_at, tk.ticket_number, tk.title AS ticket_title
          FROM task_rejections tr
          LEFT JOIN tickets tk ON tk.id = tr.ticket_id
          WHERE tr.employee_id = ?
          ORDER BY tr.created_at DESC
          LIMIT 5
        `)
        .all(t.id);

      return {
        ...t,
        completed_count: completed,
        active_count: Number(t.active_count || 0),
        rejection_count: rejected,
        report_count: reports,
        score,
        rejections,
      };
    });

    sendJson(ctx.res, 200, { evaluations });
  });
}
