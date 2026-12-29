import { requireAuth } from '../middleware/auth.js';
import { sendJson, todayIsoDate } from '../utils/http.js';

export function registerDashboardRoutes(router) {
  router.get('/api/dashboard', requireAuth, (ctx) => {
    const today = todayIsoDate();
    const totalEmployees = ctx.db
      .prepare("SELECT COUNT(*) AS cnt FROM employees WHERE status != 'inactive'")
      .get().cnt;
    const onLeaveEmployees = ctx.db
      .prepare("SELECT COUNT(*) AS cnt FROM employees WHERE status = 'on_leave'")
      .get().cnt;

    const presentToday = ctx.db
      .prepare("SELECT COUNT(*) AS cnt FROM attendance WHERE work_date = ? AND status IN ('present', 'late')")
      .get(today).cnt;
    const lateToday = ctx.db
      .prepare("SELECT COUNT(*) AS cnt FROM attendance WHERE work_date = ? AND status = 'late'")
      .get(today).cnt;

    const pendingLeaves = ctx.db
      .prepare("SELECT COUNT(*) AS cnt FROM leave_requests WHERE status = 'pending'")
      .get().cnt;

    const allTickets = ctx.db.prepare('SELECT * FROM tickets').all();
    const now = Date.now();
    let openCount = 0;
    let inProgressCount = 0;
    let waitingCount = 0;
    let resolvedCount = 0;
    let criticalOpen = 0;
    let unassignedCount = 0;
    let slaCompliantCount = 0;
    let totalResponseMinutes = 0;
    let respondedCount = 0;
    let totalResolveMinutes = 0;
    let resolvedTimingCount = 0;

    for (const t of allTickets) {
      const isClosed = t.status === 'resolved' || t.status === 'closed';
      if (t.status === 'open') openCount++;
      if (t.status === 'in_progress') inProgressCount++;
      if (t.status === 'waiting') waitingCount++;
      if (isClosed) resolvedCount++;
      if (!isClosed && t.priority === 'critical') criticalOpen++;
      if (!isClosed && !t.assignee_id) unassignedCount++;

      const resolveDueMs = new Date(t.sla_resolve_due_at).getTime();
      const effectiveEnd = t.resolved_at ? new Date(t.resolved_at).getTime() : now;
      if (effectiveEnd <= resolveDueMs) {
        slaCompliantCount++;
      }

      if (t.first_responded_at) {
        const diff = (new Date(t.first_responded_at).getTime() - new Date(t.created_at).getTime()) / 60_000;
        if (diff >= 0) {
          totalResponseMinutes += diff;
          respondedCount++;
        }
      }
      if (t.resolved_at) {
        const diff = (new Date(t.resolved_at).getTime() - new Date(t.created_at).getTime()) / 60_000;
        if (diff >= 0) {
          totalResolveMinutes += diff;
          resolvedTimingCount++;
        }
      }
    }

    const totalTickets = allTickets.length;
    const slaComplianceRate = totalTickets ? Math.round((slaCompliantCount / totalTickets) * 100) : 100;
    const avgResponseMinutes = respondedCount ? Math.round(totalResponseMinutes / respondedCount) : 0;
    const avgResolveMinutes = resolvedTimingCount ? Math.round(totalResolveMinutes / resolvedTimingCount) : 0;

    const byPriority = ctx.db
      .prepare('SELECT priority, COUNT(*) AS count FROM tickets GROUP BY priority')
      .all();

    const teamWorkload = ctx.db
      .prepare(`
        SELECT e.id, e.full_name, e.job_title, e.avatar_color, e.status,
               SUM(CASE WHEN t.status IN ('open', 'in_progress', 'waiting') THEN 1 ELSE 0 END) AS active_tickets,
               SUM(CASE WHEN t.status IN ('resolved', 'closed') THEN 1 ELSE 0 END) AS resolved_tickets
        FROM employees e
        LEFT JOIN tickets t ON t.assignee_id = e.id
        WHERE e.role IN ('agent', 'supervisor') AND e.status != 'inactive'
        GROUP BY e.id
        ORDER BY active_tickets DESC, resolved_tickets DESC
      `)
      .all();

    const urgentTickets = ctx.db
      .prepare(`
        SELECT t.id, t.ticket_number, t.title, t.priority, t.status, t.sla_resolve_due_at,
               a.full_name AS assignee_name
        FROM tickets t
        LEFT JOIN employees a ON a.id = t.assignee_id
        WHERE t.status NOT IN ('resolved', 'closed')
        ORDER BY CASE t.priority WHEN 'critical' THEN 1 WHEN 'high' THEN 2 WHEN 'medium' THEN 3 ELSE 4 END,
                 t.sla_resolve_due_at ASC
        LIMIT 4
      `)
      .all();

    const unreadNotifications = ctx.db
      .prepare('SELECT COUNT(*) AS cnt FROM notifications WHERE employee_id = ? AND is_read = 0')
      .get(ctx.user.id).cnt;

    sendJson(ctx.res, 200, {
      kpis: {
        totalEmployees,
        presentToday,
        lateToday,
        onLeaveEmployees,
        pendingLeaves,
        totalTickets,
        openCount,
        inProgressCount,
        waitingCount,
        resolvedCount,
        criticalOpen,
        unassignedCount,
        slaComplianceRate,
        avgResponseMinutes,
        avgResolveMinutes,
        unreadNotifications,
      },
      byPriority,
      teamWorkload: teamWorkload.map((w) => ({
        ...w,
        active_tickets: w.active_tickets || 0,
        resolved_tickets: w.resolved_tickets || 0,
      })),
      urgentTickets,
    });
  });
}
