import { requireAuth } from '../middleware/auth.js';
import { haversineMeters, isValidCoord } from '../utils/geo.js';
import { HttpError, sendJson, todayIsoDate } from '../utils/http.js';
import { hasPermission } from '../utils/permissions.js';

const DEFAULT_RETURN_SPEED_KMH = 35;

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

  router.get('/api/dashboard/live-presence', requireAuth, (ctx) => {
    const canView =
      ctx.user.is_owner === 1 ||
      ctx.user.role === 'admin' ||
      ctx.user.role === 'supervisor' ||
      hasPermission(ctx.user, 'view_all_attendance') ||
      hasPermission(ctx.user, 'view_map') ||
      hasPermission(ctx.user, 'monitor_all_orders') ||
      hasPermission(ctx.user, 'manage_tasks');
    if (!canView) {
      throw new HttpError(403, 'لا تملك صلاحية عرض الحالة اللحظية للفريق');
    }

    const today = todayIsoDate();
    const nowMs = Date.now();
    const zone = ctx.db
      .prepare('SELECT id, name, address, lat, lng, radius_meters FROM geofence_zones WHERE is_active = 1 ORDER BY id ASC LIMIT 1')
      .get();
    const hasGeofence = Boolean(zone && isValidCoord(Number(zone.lat), Number(zone.lng)));

    let avgSpeedKmh = DEFAULT_RETURN_SPEED_KMH;
    const speedRow = ctx.db
      .prepare("SELECT value_json FROM app_settings WHERE key = 'avg_return_speed_kmh'")
      .get();
    if (speedRow && speedRow.value_json) {
      try {
        const parsedSpeed = Number(JSON.parse(speedRow.value_json));
        if (Number.isFinite(parsedSpeed) && parsedSpeed >= 5 && parsedSpeed <= 120) {
          avgSpeedKmh = parsedSpeed;
        }
      } catch {
        // Ignore invalid setting JSON and keep default speed
      }
    }

    const activeTaskRows = ctx.db
      .prepare(`
        SELECT t.id AS ticket_id, t.ticket_number, t.title, t.requester_name AS client_name,
               t.client_address, t.field_status, t.status, t.priority,
               t.started_trip_at, t.arrived_at, t.work_started_at, t.updated_at,
               e.id AS employee_id, e.full_name, e.job_title, e.avatar_color,
               d.name AS department_name
        FROM tickets t
        JOIN employees e ON e.id = t.assignee_id
        LEFT JOIN departments d ON d.id = e.department_id
        WHERE t.field_status IN ('started_trip', 'arrived', 'work_started')
          AND t.status != 'closed'
          AND e.status != 'inactive'
        ORDER BY COALESCE(t.work_started_at, t.arrived_at, t.started_trip_at, t.updated_at) DESC
      `)
      .all();

    const onTaskEmpIds = new Set();
    const onTask = [];
    for (const r of activeTaskRows) {
      if (onTaskEmpIds.has(r.employee_id)) continue;
      onTaskEmpIds.add(r.employee_id);
      const refIso = r.work_started_at || r.arrived_at || r.started_trip_at || r.updated_at;
      const elapsedMinutes = refIso ? Math.max(0, Math.round((nowMs - new Date(refIso).getTime()) / 60_000)) : 0;
      onTask.push({
        employee_id: r.employee_id,
        full_name: r.full_name,
        job_title: r.job_title,
        department_name: r.department_name || '',
        avatar_color: r.avatar_color || '#0F766E',
        ticket_id: r.ticket_id,
        ticket_number: r.ticket_number,
        title: r.title,
        client_name: r.client_name || '',
        client_address: r.client_address || '',
        field_status: r.field_status,
        priority: r.priority,
        started_trip_at: r.started_trip_at,
        arrived_at: r.arrived_at,
        work_started_at: r.work_started_at,
        elapsed_minutes: elapsedMinutes,
      });
    }

    const returningRows = ctx.db
      .prepare(`
        SELECT t.id AS ticket_id, t.ticket_number, t.title, t.requester_name AS client_name,
               t.client_address, t.field_status, t.departed_at, t.returning_started_at,
               t.return_eta_minutes, t.updated_at,
               e.id AS employee_id, e.full_name, e.job_title, e.avatar_color,
               e.current_lat, e.current_lng, e.location_updated_at,
               d.name AS department_name
        FROM tickets t
        JOIN employees e ON e.id = t.assignee_id
        LEFT JOIN departments d ON d.id = e.department_id
        WHERE t.field_status IN ('returning_to_company', 'departed')
          AND t.returned_to_company_at IS NULL
          AND COALESCE(t.returning_started_at, t.departed_at, t.updated_at) LIKE ?
          AND e.status != 'inactive'
        ORDER BY COALESCE(t.returning_started_at, t.departed_at, t.updated_at) DESC
      `)
      .all(`${today}%`);

    const returningEmpIds = new Set();
    const returnedBackEmpIds = new Set();
    const returning = [];
    for (const r of returningRows) {
      if (onTaskEmpIds.has(r.employee_id) || returningEmpIds.has(r.employee_id)) continue;

      let distanceKm = null;
      let etaMinutes = null;
      let etaSource = 'unknown';

      const refStartIso = r.returning_started_at || r.departed_at || r.updated_at;
      const refStartMs = refStartIso ? new Date(refStartIso).getTime() : 0;
      const locUpdatedMs = r.location_updated_at ? new Date(r.location_updated_at).getTime() : 0;
      const hasEmpCoord = r.current_lat !== null && r.current_lat !== undefined &&
        r.current_lng !== null && r.current_lng !== undefined &&
        isValidCoord(Number(r.current_lat), Number(r.current_lng));

      if (hasGeofence && hasEmpCoord) {
        const distMeters = haversineMeters(
          Number(r.current_lat),
          Number(r.current_lng),
          Number(zone.lat),
          Number(zone.lng),
        );
        if (distMeters <= Number(zone.radius_meters || 200) && locUpdatedMs >= refStartMs) {
          returnedBackEmpIds.add(r.employee_id);
          continue;
        }
        distanceKm = Math.round((distMeters / 1000) * 10) / 10;
      }

      if (r.return_eta_minutes !== null && r.return_eta_minutes !== undefined && Number(r.return_eta_minutes) > 0) {
        const elapsedSinceStart = refStartMs > 0 ? Math.max(0, Math.floor((nowMs - refStartMs) / 60_000)) : 0;
        etaMinutes = Math.max(1, Number(r.return_eta_minutes) - elapsedSinceStart);
        etaSource = 'manual';
      } else if (distanceKm !== null) {
        etaMinutes = Math.max(1, Math.round((distanceKm / avgSpeedKmh) * 60));
        etaSource = 'gps';
      }

      returningEmpIds.add(r.employee_id);
      returning.push({
        employee_id: r.employee_id,
        full_name: r.full_name,
        job_title: r.job_title,
        department_name: r.department_name || '',
        avatar_color: r.avatar_color || '#B45309',
        ticket_id: r.ticket_id,
        ticket_number: r.ticket_number,
        title: r.title,
        client_name: r.client_name || '',
        field_status: r.field_status,
        departed_at: r.departed_at,
        returning_started_at: r.returning_started_at,
        distance_km: distanceKm,
        eta_minutes: etaMinutes,
        eta_source: etaSource,
        last_location_at: r.location_updated_at,
        current_lat: r.current_lat,
        current_lng: r.current_lng,
      });
    }

    returning.sort((a, b) => {
      if (a.eta_minutes === null && b.eta_minutes === null) return 0;
      if (a.eta_minutes === null) return 1;
      if (b.eta_minutes === null) return -1;
      return a.eta_minutes - b.eta_minutes;
    });

    const attendanceRows = ctx.db
      .prepare(`
        SELECT a.employee_id, a.check_in AS check_in_at, a.status, a.within_zone, a.approval_status, a.zone_name,
               a.distance_meters, e.full_name, e.job_title, e.avatar_color,
               d.name AS department_name
        FROM attendance a
        JOIN employees e ON e.id = a.employee_id
        LEFT JOIN departments d ON d.id = e.department_id
        WHERE a.work_date = ?
          AND a.check_in IS NOT NULL
          AND a.check_out IS NULL
          AND e.status != 'inactive'
        ORDER BY a.check_in DESC
      `)
      .all(today);

    const inOffice = [];
    const seenOfficeIds = new Set();
    for (const r of attendanceRows) {
      if (onTaskEmpIds.has(r.employee_id) || returningEmpIds.has(r.employee_id) || seenOfficeIds.has(r.employee_id)) {
        continue;
      }
      seenOfficeIds.add(r.employee_id);
      inOffice.push({
        employee_id: r.employee_id,
        full_name: r.full_name,
        job_title: r.job_title,
        department_name: r.department_name || '',
        avatar_color: r.avatar_color || '#047857',
        check_in_at: r.check_in_at,
        status: r.status,
        within_zone: Number(r.within_zone ?? 1) === 1,
        approval_status: r.approval_status || 'approved',
        zone_name: r.zone_name || '',
        distance_meters: r.distance_meters,
        returned_from_field: returnedBackEmpIds.has(r.employee_id),
      });
    }

    const nearestEtaMinutes = returning.find((item) => item.eta_minutes !== null)?.eta_minutes ?? null;

    sendJson(ctx.res, 200, {
      generated_at: new Date(nowMs).toISOString(),
      summary: {
        in_office_count: inOffice.length,
        on_task_count: onTask.length,
        returning_count: returning.length,
        nearest_eta_minutes: nearestEtaMinutes,
        avg_speed_kmh: avgSpeedKmh,
        has_geofence: hasGeofence,
        geofence_name: zone?.name || '',
      },
      in_office: inOffice,
      on_task: onTask,
      returning,
    });
  });
}
