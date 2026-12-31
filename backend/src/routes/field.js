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

  // Monthly / Yearly Points Leaderboard (tasks + response + expected time + reports + attendance - rejections - penalties)
  router.get('/api/evaluations/points', requireAuth, (ctx) => {
    const period = ctx.query.period === 'year' ? 'year' : 'month';
    const now = new Date();
    const defaultVal = period === 'year'
      ? now.toISOString().slice(0, 4)
      : now.toISOString().slice(0, 7);
    const periodValue = String(ctx.query.value || defaultVal);
    const likePrefix = `${periodValue}%`;

    const isMgr = ctx.user.role === 'admin' || ctx.user.role === 'supervisor' || ctx.user.permissions?.view_evaluations === true;
    const empRows = isMgr
      ? ctx.db.prepare(`
          SELECT e.id, e.full_name, e.job_title, e.avatar_color, e.role, d.name AS department_name
          FROM employees e
          LEFT JOIN departments d ON d.id = e.department_id
          WHERE e.role != 'client' AND e.status != 'inactive'
          ORDER BY e.id ASC
        `).all()
      : ctx.db.prepare(`
          SELECT e.id, e.full_name, e.job_title, e.avatar_color, e.role, d.name AS department_name
          FROM employees e
          LEFT JOIN departments d ON d.id = e.department_id
          WHERE e.id = ?
        `).all(ctx.user.id);

    const leaderboard = empRows.map((emp) => {
      // Completed tasks in period
      const doneTasks = ctx.db.prepare(`
        SELECT id, created_at, started_trip_at, work_started_at, completed_at, resolved_at, expected_minutes, client_rating
        FROM tickets
        WHERE assignee_id = ? AND status IN ('resolved', 'closed')
          AND COALESCE(resolved_at, completed_at, updated_at) LIKE ?
      `).all(emp.id, likePrefix);

      let taskPoints = 0;
      let responsePoints = 0;
      let timePoints = 0;
      let ratingPoints = 0;
      let totalActualMin = 0;
      let totalExpectedMin = 0;
      let responseSamples = 0;
      let totalResponseMin = 0;

      for (const tk of doneTasks) {
        taskPoints += 10;
        const cr = Number(tk.client_rating || 0);
        if (cr === 5) ratingPoints += 5;
        else if (cr === 4) ratingPoints += 3;
        else if (cr === 3) ratingPoints += 1;
        else if (cr === 1 || cr === 2) ratingPoints -= 2;
        const expected = Number(tk.expected_minutes || 60);
        totalExpectedMin += expected;

        // Fast response: started trip/work within 30 min of creation
        if (tk.started_trip_at || tk.work_started_at) {
          const startMs = new Date(tk.started_trip_at || tk.work_started_at).getTime();
          const createMs = new Date(tk.created_at).getTime();
          const respMin = Math.max(0, Math.round((startMs - createMs) / 60_000));
          totalResponseMin += respMin;
          responseSamples += 1;
          if (respMin <= 30) responsePoints += 5;
          else if (respMin <= 60) responsePoints += 2;
        }

        // Actual duration summed from task_visits if present, else completed - work_started
        const visitSum = ctx.db.prepare('SELECT COALESCE(SUM(duration_minutes), 0) AS total FROM task_visits WHERE ticket_id = ?').get(tk.id);
        let actual = Number(visitSum?.total || 0);
        if (actual <= 0 && tk.work_started_at && (tk.completed_at || tk.resolved_at)) {
          actual = Math.max(1, Math.round((new Date(tk.completed_at || tk.resolved_at).getTime() - new Date(tk.work_started_at).getTime()) / 60_000));
        }
        totalActualMin += actual;
        if (actual > 0 && actual <= expected) {
          timePoints += actual <= expected * 0.8 ? 8 : 5;
        }
      }

      // Reports written in period
      const repRow = ctx.db.prepare(`
        SELECT
          SUM(CASE WHEN report_stage = 'progress' THEN 1 ELSE 0 END) AS progress_cnt,
          SUM(CASE WHEN report_stage != 'progress' THEN 1 ELSE 0 END) AS final_cnt
        FROM task_reports
        WHERE author_id = ? AND created_at LIKE ?
      `).get(emp.id, likePrefix);
      const reportPoints = Number(repRow?.progress_cnt || 0) * 2 + Number(repRow?.final_cnt || 0) * 3;

      // Rejections in period
      const rejRow = ctx.db.prepare(`
        SELECT COUNT(*) AS cnt FROM task_rejections
        WHERE employee_id = ? AND created_at LIKE ?
      `).get(emp.id, likePrefix);
      const rejectionCount = Number(rejRow?.cnt || 0);
      const rejectionPenalty = rejectionCount * 3;

      // Attendance points in period
      const attRow = ctx.db.prepare(`
        SELECT
          SUM(CASE WHEN status = 'present' THEN 1 ELSE 0 END) AS present_cnt,
          SUM(CASE WHEN status = 'present' AND check_out IS NOT NULL THEN 1 ELSE 0 END) AS checkout_cnt,
          SUM(CASE WHEN status = 'late' THEN 1 ELSE 0 END) AS late_cnt,
          SUM(CASE WHEN status = 'absent' THEN 1 ELSE 0 END) AS absent_cnt
        FROM attendance
        WHERE employee_id = ? AND work_date LIKE ?
      `).get(emp.id, likePrefix);
      const presentCnt = Number(attRow?.present_cnt || 0);
      const checkoutCnt = Number(attRow?.checkout_cnt || 0);
      const lateCnt = Number(attRow?.late_cnt || 0);
      const absentCnt = Number(attRow?.absent_cnt || 0);
      const attendancePoints = presentCnt * 2 + checkoutCnt * 1 - lateCnt * 2 - absentCnt * 5;

      // Manual manager penalties in period
      const penalties = ctx.db.prepare(`
        SELECT p.*, i.full_name AS issued_by_name
        FROM point_penalties p
        LEFT JOIN employees i ON i.id = p.issued_by
        WHERE p.employee_id = ? AND p.created_at LIKE ?
        ORDER BY p.created_at DESC
      `).all(emp.id, likePrefix);
      const penaltyPoints = penalties.reduce((sum, p) => sum + Number(p.points_deducted || 0), 0);

      // Group penalties by reason_code to expose repeat patterns
      const groupedPenalties = {};
      for (const p of penalties) {
        const key = p.reason_code;
        if (!groupedPenalties[key]) {
          groupedPenalties[key] = { reason_code: key, reason_label: p.reason_label, count: 0, total_deducted: 0 };
        }
        groupedPenalties[key].count += 1;
        groupedPenalties[key].total_deducted += Number(p.points_deducted || 0);
      }

      const totalPoints = taskPoints + responsePoints + timePoints + ratingPoints + reportPoints + attendancePoints - rejectionPenalty - penaltyPoints;

      return {
        ...emp,
        period,
        period_value: periodValue,
        completed_tasks: doneTasks.length,
        avg_response_minutes: responseSamples > 0 ? Math.round(totalResponseMin / responseSamples) : 0,
        total_expected_minutes: totalExpectedMin,
        total_actual_minutes: totalActualMin,
        task_points: taskPoints,
        response_points: responsePoints,
        time_points: timePoints,
        rating_points: ratingPoints,
        report_points: reportPoints,
        attendance_points: attendancePoints,
        present_days: presentCnt,
        late_days: lateCnt,
        absent_days: absentCnt,
        rejection_count: rejectionCount,
        rejection_penalty: rejectionPenalty,
        manual_penalty_points: penaltyPoints,
        penalties_count: penalties.length,
        grouped_penalties: Object.values(groupedPenalties),
        penalties,
        total_points: totalPoints,
      };
    });

    leaderboard.sort((a, b) => b.total_points - a.total_points);
    sendJson(ctx.res, 200, {
      period,
      period_value: periodValue,
      isManager: isMgr,
      leaderboard,
    });
  });

  // Check repeat count & history for a specific employee + penalty reason_code
  router.get('/api/evaluations/penalties/:employeeId', requireAuth, (ctx) => {
    const empId = Number(ctx.params.employeeId);
    const reasonCode = String(ctx.query.reason_code || '').trim();
    const isMgr = ctx.user.role === 'admin' || ctx.user.role === 'supervisor' || ctx.user.id === empId;
    if (!isMgr) {
      return sendJson(ctx.res, 403, { error: 'غير مصرح لك بالاطلاع على سجل جزاءات هذا الموظف' });
    }
    const rows = reasonCode
      ? ctx.db.prepare(`
          SELECT * FROM point_penalties
          WHERE employee_id = ? AND reason_code = ?
          ORDER BY created_at DESC
        `).all(empId, reasonCode)
      : ctx.db.prepare(`
          SELECT * FROM point_penalties
          WHERE employee_id = ?
          ORDER BY created_at DESC
        `).all(empId);

    const nextRepeat = rows.length + 1;
    const suggestedDeduction = nextRepeat === 1 ? 5 : nextRepeat === 2 ? 10 : 15;
    sendJson(ctx.res, 200, {
      employee_id: empId,
      reason_code: reasonCode,
      previous_count: rows.length,
      next_repeat_number: nextRepeat,
      suggested_deduction: suggestedDeduction,
      last_penalty: rows[0] || null,
      penalties: rows,
    });
  });

  // Manager issues a point deduction penalty with mandatory reason & automatic repeat-violation link
  router.post('/api/evaluations/penalties', requireAuth, requireRoles('admin', 'supervisor'), async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const empId = Number(body.employee_id || 0);
    const reasonCode = String(body.reason_code || '').trim();
    const reasonLabel = String(body.reason_label || reasonCode).trim();
    const note = String(body.note || '').trim();
    if (!empId || !reasonCode) {
      return sendJson(ctx.res, 400, { error: 'يجب اختيار الموظف وسبب الجزاء' });
    }

    const prev = ctx.db.prepare(`
      SELECT id, repeat_count, points_deducted, created_at
      FROM point_penalties
      WHERE employee_id = ? AND reason_code = ?
      ORDER BY created_at DESC
      LIMIT 1
    `).get(empId, reasonCode);

    const repeatCount = prev ? Number(prev.repeat_count || 1) + 1 : 1;
    const defaultDeduction = repeatCount === 1 ? 5 : repeatCount === 2 ? 10 : 15;
    const pointsDeducted = Math.max(1, Math.min(100, Number(body.points_deducted || defaultDeduction)));
    const now = new Date().toISOString();
    const periodMonth = now.slice(0, 7);

    const info = ctx.db.prepare(`
      INSERT INTO point_penalties
        (employee_id, reason_code, reason_label, points_deducted, repeat_count, note, parent_penalty_id, issued_by, period_month, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    `).run(empId, reasonCode, reasonLabel, pointsDeducted, repeatCount, note, prev?.id || null, ctx.user.id, periodMonth, now);

    const newId = Number(info.lastInsertRowid);
    const repeatMsg = repeatCount > 1 ? ` (مخالفة متكررة رقم ${repeatCount} لنفس السبب)` : '';
    createNotification(ctx.db, {
      employeeId: empId,
      title: `خصم نقاط (−${pointsDeducted})${repeatMsg}`,
      body: `السبب: ${reasonLabel}${note ? ` — ${note}` : ''}`,
      kind: 'evaluation',
      referenceId: newId,
    });

    const created = ctx.db.prepare('SELECT * FROM point_penalties WHERE id = ?').get(newId);
    sendJson(ctx.res, 201, {
      penalty: created,
      message: repeatCount > 1
        ? `تم خصم ${pointsDeducted} نقطة وربطها بالمخالفة السابقة (التكرار رقم ${repeatCount})`
        : `تم تسجيل خصم ${pointsDeducted} نقطة وإشعار الموظف`,
    });
  });
}
