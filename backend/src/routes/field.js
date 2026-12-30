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

    // Smart reminder: detect unassigned tasks near active technicians
    const nearbyAlerts = [];
    for (const task of tasks) {
      if (task.assignee_id || task.status === 'resolved' || task.status === 'closed') continue;
      let bestTech = null;
      let bestKm = Infinity;
      for (const tech of technicians) {
        if (tech.role === 'admin' || tech.status !== 'active') continue;
        const dist = haversineKm(tech.current_lat, tech.current_lng, task.client_lat, task.client_lng);
        if (dist <= maxKm && dist < bestKm) {
          bestKm = dist;
          bestTech = tech;
        }
      }
      if (bestTech) {
        nearbyAlerts.push({
          ticket_id: task.id,
          ticket_number: task.ticket_number,
          ticket_title: task.title,
          technician_id: bestTech.id,
          technician_name: bestTech.full_name,
          distance_km: bestKm,
          priority: task.priority,
        });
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
