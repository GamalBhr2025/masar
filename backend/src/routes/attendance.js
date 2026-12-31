import { createNotification } from '../db/database.js';
import { requireAuth, requirePermission } from '../middleware/auth.js';
import { haversineMeters, isValidCoord } from '../utils/geo.js';
import { HttpError, nowIso, readJsonBody, requireFields, sendJson, todayIsoDate } from '../utils/http.js';
import { hasPermission } from '../utils/permissions.js';

export function registerAttendanceRoutes(router) {
  router.get('/api/geofence', requireAuth, (ctx) => {
    const zone = ctx.db
      .prepare('SELECT * FROM geofence_zones WHERE is_active = 1 ORDER BY id ASC LIMIT 1')
      .get();
    sendJson(ctx.res, 200, { zone: zone || null });
  });

  router.put('/api/geofence', requireAuth, requirePermission('manage_geofence'), async (ctx) => {
    const body = await readJsonBody(ctx.req);
    requireFields(body, ['name', 'lat', 'lng', 'radius_meters']);
    const lat = Number(body.lat);
    const lng = Number(body.lng);
    const radius = Math.max(20, Math.min(10000, Math.round(Number(body.radius_meters))));
    if (!isValidCoord(lat, lng)) {
      throw new HttpError(400, 'إحداثيات نطاق الشركة غير صالحة');
    }

    const existing = ctx.db.prepare('SELECT id FROM geofence_zones ORDER BY id ASC LIMIT 1').get();
    const now = nowIso();
    if (existing) {
      ctx.db
        .prepare(`
          UPDATE geofence_zones
          SET name = ?, address = ?, lat = ?, lng = ?, radius_meters = ?, is_active = 1, updated_at = ?
          WHERE id = ?
        `)
        .run(String(body.name).trim(), String(body.address || '').trim(), lat, lng, radius, now, existing.id);
    } else {
      ctx.db
        .prepare(`
          INSERT INTO geofence_zones (name, address, lat, lng, radius_meters, is_active, updated_at)
          VALUES (?, ?, ?, ?, ?, 1, ?)
        `)
        .run(String(body.name).trim(), String(body.address || '').trim(), lat, lng, radius, now);
    }

    const zone = ctx.db.prepare('SELECT * FROM geofence_zones ORDER BY id ASC LIMIT 1').get();
    sendJson(ctx.res, 200, { zone, message: 'تم حفظ نطاق الحضور للشركة بنجاح' });
  });

  function getAttendanceRules(db) {
    const defaults = {
      latest_check_in_time: '', // HH:MM (empty = disabled)
      latest_check_out_time: '', // HH:MM (empty = disabled)
      enforce_checkout_zone: true,
      timezone_offset_minutes: 120, // Egypt UTC+2 default
    };
    const row = db.prepare("SELECT value_json FROM app_settings WHERE key = 'attendance_rules'").get();
    if (!row) return defaults;
    try {
      const parsed = JSON.parse(row.value_json);
      return {
        latest_check_in_time: typeof parsed?.latest_check_in_time === 'string' ? parsed.latest_check_in_time.trim() : '',
        latest_check_out_time: typeof parsed?.latest_check_out_time === 'string' ? parsed.latest_check_out_time.trim() : '',
        enforce_checkout_zone: parsed?.enforce_checkout_zone !== false,
        timezone_offset_minutes: Number.isFinite(Number(parsed?.timezone_offset_minutes))
          ? Number(parsed.timezone_offset_minutes)
          : 120,
      };
    } catch {
      return defaults;
    }
  }

  function isPastLocalTime(nowDate, hhmm, offsetMinutes = 120) {
    if (!hhmm || !/^\d{2}:\d{2}$/.test(hhmm)) return false;
    const [th, tm] = hhmm.split(':').map(Number);
    const localMs = nowDate.getTime() + offsetMinutes * 60_000;
    const local = new Date(localMs);
    const curMin = local.getUTCHours() * 60 + local.getUTCMinutes();
    const targetMin = th * 60 + tm;
    return curMin > targetMin;
  }

  function notifyAttendanceReviewers(db, actorId, title, body, referenceId) {
    const candidates = db
      .prepare(`
        SELECT e.id, e.role, e.is_owner, e.permissions_json, d.settings_json AS department_settings_json
        FROM employees e
        LEFT JOIN departments d ON d.id = e.department_id
        WHERE e.id != ? AND e.status != 'inactive'
      `)
      .all(actorId);
    for (const c of candidates) {
      let canApprove = c.is_owner === 1 || c.role === 'admin' || c.role === 'supervisor';
      if (!canApprove) {
        try {
          const p = c.permissions_json ? JSON.parse(c.permissions_json) : {};
          const ds = c.department_settings_json ? JSON.parse(c.department_settings_json) : {};
          canApprove = p.approve_outside_attendance === true || ds.approve_outside_attendance === true;
        } catch {
          canApprove = false;
        }
      }
      if (canApprove) {
        createNotification(db, {
          employeeId: c.id,
          title,
          body,
          kind: 'attendance',
          referenceId,
        });
      }
    }
  }

  function applyOfficialShiftTime(baseIso, hhmm, offsetMinutes = 120) {
    if (!hhmm || !/^\d{2}:\d{2}$/.test(hhmm)) return baseIso;
    const [sh, sm] = hhmm.split(':').map(Number);
    const d = new Date(new Date(baseIso).getTime() + offsetMinutes * 60_000);
    d.setUTCHours(sh, sm, 0, 0);
    return new Date(d.getTime() - offsetMinutes * 60_000).toISOString();
  }

  router.get('/api/attendance/rules', requireAuth, (ctx) => {
    sendJson(ctx.res, 200, { rules: getAttendanceRules(ctx.db) });
  });

  router.put('/api/attendance/rules', requireAuth, requirePermission('manage_geofence'), async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const current = getAttendanceRules(ctx.db);
    const cleanTime = (v, fallback) => {
      if (v === undefined) return fallback;
      const s = String(v || '').trim();
      if (!s) return '';
      if (!/^\d{2}:\d{2}$/.test(s)) {
        throw new HttpError(400, `صيغة الوقت غير صالحة (${s}) — استخدم الصيغة HH:MM مثل 09:30`);
      }
      return s;
    };
    const next = {
      latest_check_in_time: cleanTime(body.latest_check_in_time, current.latest_check_in_time),
      latest_check_out_time: cleanTime(body.latest_check_out_time, current.latest_check_out_time),
      enforce_checkout_zone: body.enforce_checkout_zone !== undefined ? Boolean(body.enforce_checkout_zone) : current.enforce_checkout_zone,
      timezone_offset_minutes: body.timezone_offset_minutes !== undefined
        ? Math.max(-720, Math.min(840, Number(body.timezone_offset_minutes) || 0))
        : current.timezone_offset_minutes,
    };
    ctx.db.prepare(`
      INSERT INTO app_settings (key, value_json, updated_at)
      VALUES ('attendance_rules', ?, ?)
      ON CONFLICT(key) DO UPDATE SET value_json = excluded.value_json, updated_at = excluded.updated_at
    `).run(JSON.stringify(next), nowIso());
    sendJson(ctx.res, 200, { rules: next, message: 'تم حفظ قواعد أوقات الحضور والانصراف بنجاح' });
  });

  router.get('/api/attendance', requireAuth, (ctx) => {
    const workDate = ctx.query.date || todayIsoDate();
    const myOnly = ctx.query.mine === 'true';

    const params = [workDate];
    let filterSql = 'WHERE a.work_date = ?';
    if (myOnly || !hasPermission(ctx.user, 'view_all_attendance')) {
      filterSql += ' AND a.employee_id = ?';
      params.push(ctx.user.id);
    }

    const records = ctx.db
      .prepare(`
        SELECT a.*, e.full_name AS employee_name, e.job_title, e.avatar_color,
               d.name AS department_name, s.name AS shift_name,
               s.start_time AS shift_start_time, s.end_time AS shift_end_time
        FROM attendance a
        JOIN employees e ON e.id = a.employee_id
        LEFT JOIN departments d ON d.id = e.department_id
        LEFT JOIN shifts s ON s.id = e.shift_id
        ${filterSql}
        ORDER BY a.check_in DESC
      `)
      .all(...params);

    const todayMine = ctx.db
      .prepare('SELECT * FROM attendance WHERE employee_id = ? AND work_date = ?')
      .get(ctx.user.id, todayIsoDate());

    const zone = ctx.db
      .prepare('SELECT * FROM geofence_zones WHERE is_active = 1 ORDER BY id ASC LIMIT 1')
      .get();

    const summary = ctx.db
      .prepare(`
        SELECT
          COUNT(*) AS total_logged,
          SUM(CASE WHEN status = 'present' THEN 1 ELSE 0 END) AS present_count,
          SUM(CASE WHEN status = 'late' THEN 1 ELSE 0 END) AS late_count,
          SUM(CASE WHEN status = 'leave' THEN 1 ELSE 0 END) AS leave_count
        FROM attendance
        WHERE work_date = ?
      `)
      .get(workDate);

    const myHistory = ctx.db
      .prepare(`
        SELECT a.*, e.full_name AS employee_name, e.job_title, e.avatar_color,
               s.name AS shift_name, s.start_time AS shift_start_time, s.end_time AS shift_end_time
        FROM attendance a
        JOIN employees e ON e.id = a.employee_id
        LEFT JOIN shifts s ON s.id = e.shift_id
        WHERE a.employee_id = ?
        ORDER BY a.work_date DESC
        LIMIT 14
      `)
      .all(ctx.user.id);

    const canReviewOutside = hasPermission(ctx.user, 'approve_outside_attendance');
    const outsidePending = canReviewOutside
      ? ctx.db
          .prepare(`
            SELECT a.*, e.full_name AS employee_name, e.job_title, e.avatar_color,
                   d.name AS department_name, s.name AS shift_name,
                   s.start_time AS shift_start_time, s.end_time AS shift_end_time
            FROM attendance a
            JOIN employees e ON e.id = a.employee_id
            LEFT JOIN departments d ON d.id = e.department_id
            LEFT JOIN shifts s ON s.id = e.shift_id
            WHERE a.approval_status = 'pending' OR a.check_out_approval_status = 'pending'
            ORDER BY COALESCE(a.check_out, a.check_in) DESC
          `)
          .all()
      : [];

    sendJson(ctx.res, 200, {
      date: workDate,
      zone: zone || null,
      rules: getAttendanceRules(ctx.db),
      myToday: todayMine || null,
      myHistory,
      outsidePending,
      summary: {
        totalLogged: summary.total_logged || 0,
        presentCount: summary.present_count || 0,
        lateCount: summary.late_count || 0,
        leaveCount: summary.leave_count || 0,
        pendingOutsideCount: outsidePending.length,
      },
      records,
    });
  });

  router.get('/api/employees/:id/attendance', requireAuth, (ctx) => {
    const targetId = Number(ctx.params.id);
    if (ctx.user.id !== targetId && !hasPermission(ctx.user, 'view_all_attendance')) {
      throw new HttpError(403, 'لا يمكنك عرض سجل حضور موظف آخر');
    }
    const history = ctx.db
      .prepare(`
        SELECT a.*, e.full_name AS employee_name, e.job_title, e.avatar_color
        FROM attendance a
        JOIN employees e ON e.id = a.employee_id
        WHERE a.employee_id = ?
        ORDER BY a.work_date DESC
        LIMIT 20
      `)
      .all(targetId);
    sendJson(ctx.res, 200, { records: history });
  });

  router.post('/api/attendance/check-in', requireAuth, async (ctx) => {
    const body = await readJsonBody(ctx.req);
    const today = todayIsoDate();
    const existing = ctx.db
      .prepare('SELECT * FROM attendance WHERE employee_id = ? AND work_date = ?')
      .get(ctx.user.id, today);

    if (existing && existing.check_in) {
      throw new HttpError(409, 'تم تسجيل حضورك لهذا اليوم مسبقاً');
    }

    const zone = ctx.db
      .prepare('SELECT * FROM geofence_zones WHERE is_active = 1 ORDER BY id ASC LIMIT 1')
      .get();

    let distanceMeters = null;
    let withinZone = 1;
    let checkInLat = null;
    let checkInLng = null;
    const outsideReason = String(body.outside_reason || '').trim();

    const rules = getAttendanceRules(ctx.db);
    const now = new Date();
    const isLateCutoff = isPastLocalTime(now, rules.latest_check_in_time, rules.timezone_offset_minutes);

    if (zone) {
      if (body.lat === undefined || body.lng === undefined) {
        throw new HttpError(400, 'يجب إرسال الموقع الجغرافي (lat/lng) للتحقق من نطاق الشركة');
      }
      checkInLat = Number(body.lat);
      checkInLng = Number(body.lng);
      if (!isValidCoord(checkInLat, checkInLng)) {
        throw new HttpError(400, 'إحداثيات الموقع غير صالحة');
      }
      distanceMeters = haversineMeters(checkInLat, checkInLng, zone.lat, zone.lng);
      withinZone = distanceMeters <= zone.radius_meters ? 1 : 0;
      if (!withinZone && !outsideReason) {
        throw new HttpError(
          403,
          `أنت خارج نطاق الشركة المحدد (${zone.name}). المسافة الحالية: ${distanceMeters} م والمسموح: ${zone.radius_meters} م. يمكنك إرسال طلب حضور استثنائي بكتابة السبب.`,
          { distance_meters: distanceMeters, radius_meters: zone.radius_meters, pending_required: true, reason_type: 'outside_zone' }
        );
      }
    }

    if (isLateCutoff && !outsideReason) {
      throw new HttpError(
        403,
        `تجاوزت أقصى وقت مسموح لتسجيل الحضور (${rules.latest_check_in_time}). يرجى كتابة سبب التأخير لإرسال الطلب لموافقة المدير.`,
        { pending_required: true, reason_type: !withinZone ? 'both' : 'late_check_in' }
      );
    }

    let status = 'present';
    let approvalStatus = 'approved';
    let pendingReasonType = '';

    if (!withinZone && isLateCutoff) {
      status = 'pending_approval';
      approvalStatus = 'pending';
      pendingReasonType = 'both';
    } else if (!withinZone) {
      status = 'pending_approval';
      approvalStatus = 'pending';
      pendingReasonType = 'outside_zone';
    } else if (isLateCutoff) {
      status = 'pending_approval';
      approvalStatus = 'pending';
      pendingReasonType = 'late_check_in';
    } else if (ctx.user.shift_start_time) {
      const [sh, sm] = ctx.user.shift_start_time.split(':').map(Number);
      const shiftStart = new Date(now);
      shiftStart.setUTCHours(sh, sm, 0, 0);
      const graceMs = (ctx.user.shift_grace_minutes || 15) * 60_000;
      if (now.getTime() > shiftStart.getTime() + graceMs) {
        status = 'late';
      }
    }

    if (existing) {
      ctx.db
        .prepare(`
          UPDATE attendance
          SET check_in = ?, status = ?, check_in_lat = ?, check_in_lng = ?,
              distance_meters = ?, within_zone = ?, zone_name = ?,
              approval_status = ?, outside_reason = ?, pending_reason_type = ?, notes = ?
          WHERE id = ?
        `)
        .run(
          now.toISOString(), status, checkInLat, checkInLng,
          distanceMeters, withinZone, zone?.name || '',
          approvalStatus, outsideReason, pendingReasonType, String(body.notes || '').trim(), existing.id
        );
    } else {
      ctx.db
        .prepare(`
          INSERT INTO attendance
            (employee_id, work_date, check_in, status, work_minutes,
             check_in_lat, check_in_lng, distance_meters, within_zone, zone_name,
             approval_status, outside_reason, pending_reason_type, notes)
          VALUES (?, ?, ?, ?, 0, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        `)
        .run(
          ctx.user.id, today, now.toISOString(), status,
          checkInLat, checkInLng, distanceMeters, withinZone, zone?.name || '',
          approvalStatus, outsideReason, pendingReasonType, String(body.notes || '').trim()
        );
    }

    const record = ctx.db
      .prepare('SELECT * FROM attendance WHERE employee_id = ? AND work_date = ?')
      .get(ctx.user.id, today);

    if (approvalStatus === 'pending') {
      const reasonLabel = pendingReasonType === 'both'
        ? 'خارج النطاق وبعد أقصى وقت'
        : pendingReasonType === 'late_check_in'
          ? `بعد أقصى وقت (${rules.latest_check_in_time})`
          : `خارج النطاق (${distanceMeters} م)`;
      notifyAttendanceReviewers(
        ctx.db,
        ctx.user.id,
        `طلب حضور معلّق — ${ctx.user.full_name}`,
        `${reasonLabel} • السبب: ${outsideReason}`,
        record.id,
      );
    }

    sendJson(ctx.res, 201, {
      record,
      message: approvalStatus === 'pending'
        ? 'تم إرسال طلب الحضور كمعلّق بانتظار موافقة المدير والمحاسب.'
        : status === 'late'
          ? `تم تسجيل الحضور (متأخر) داخل النطاق — ${distanceMeters ?? 0} م`
          : `تم تسجيل الحضور داخل نطاق الشركة بنجاح — ${distanceMeters ?? 0} م`,
    });
  });

  router.post('/api/attendance/:id/review-outside', requireAuth, requirePermission('approve_outside_attendance'), async (ctx) => {
    const id = Number(ctx.params.id);
    const existing = ctx.db
      .prepare(`
        SELECT a.*, s.start_time AS shift_start_time, s.end_time AS shift_end_time, s.grace_minutes AS shift_grace_minutes
        FROM attendance a
        JOIN employees e ON e.id = a.employee_id
        LEFT JOIN shifts s ON s.id = e.shift_id
        WHERE a.id = ?
      `)
      .get(id);
    if (!existing) throw new HttpError(404, 'سجل الحضور غير موجود');

    const body = await readJsonBody(ctx.req);
    requireFields(body, ['decision']);
    const kind = body.kind === 'check_out' ? 'check_out' : 'check_in';
    const rawDecision = String(body.decision);
    const decisionMap = {
      approve: 'approve_actual',
      approve_real: 'approve_actual',
      approve_actual: 'approve_actual',
      approve_official: 'approve_official',
      reject: 'reject',
    };
    const decision = decisionMap[rawDecision];
    if (!decision) {
      throw new HttpError(400, 'قرار المراجعة غير صالح');
    }
    const reviewNote = String(body.review_note || '').trim();
    if (decision === 'reject' && !reviewNote) {
      throw new HttpError(400, 'يجب كتابة سبب الرفض ليظهر للموظف');
    }
    const now = nowIso();
    const rules = getAttendanceRules(ctx.db);

    if (kind === 'check_out') {
      if (existing.check_out_approval_status !== 'pending') {
        throw new HttpError(409, 'تمت مراجعة طلب الانصراف مسبقاً');
      }
      let finalCheckOut = existing.check_out;
      let nextApproval = decision === 'reject' ? 'rejected' : 'approved';
      if (decision === 'approve_official' && existing.check_out) {
        finalCheckOut = applyOfficialShiftTime(existing.check_out, existing.shift_end_time || '16:30', rules.timezone_offset_minutes);
      }
      const workMinutes = existing.check_in && finalCheckOut
        ? Math.max(0, Math.round((new Date(finalCheckOut).getTime() - new Date(existing.check_in).getTime()) / 60_000))
        : existing.work_minutes;
      ctx.db.prepare(`
        UPDATE attendance
        SET check_out = ?, work_minutes = ?, check_out_approval_status = ?,
            check_out_reviewed_by = ?, check_out_review_note = ?, check_out_reviewed_at = ?
        WHERE id = ?
      `).run(finalCheckOut, workMinutes, nextApproval, ctx.user.id, reviewNote, now, id);

      createNotification(ctx.db, {
        employeeId: existing.employee_id,
        title: decision === 'reject'
          ? 'تم رفض طلب الانصراف المعلّق'
          : decision === 'approve_official'
            ? 'تم اعتماد الانصراف بالوقت الرسمي للوردية'
            : 'تم اعتماد الانصراف بالوقت الفعلي',
        body: reviewNote || 'تم تحديث حالة انصرافك.',
        kind: 'attendance',
        referenceId: id,
      });

      const updated = ctx.db.prepare('SELECT * FROM attendance WHERE id = ?').get(id);
      return sendJson(ctx.res, 200, {
        record: updated,
        message: decision === 'reject'
          ? 'تم رفض طلب الانصراف وإرسال السبب للموظف'
          : decision === 'approve_official'
            ? 'تم اعتماد الانصراف بالوقت الرسمي للوردية'
            : 'تم اعتماد الانصراف بالوقت الفعلي',
      });
    }

    if (existing.approval_status !== 'pending') {
      throw new HttpError(409, 'تمت مراجعة هذا الطلب مسبقاً');
    }

    let nextStatus = 'absent';
    let nextApproval = 'rejected';
    let finalCheckIn = existing.check_in;
    if (decision === 'approve_actual') {
      nextApproval = 'approved';
      nextStatus = 'present';
      if (existing.shift_start_time && existing.check_in) {
        const ci = new Date(existing.check_in);
        const [sh, sm] = existing.shift_start_time.split(':').map(Number);
        const shiftStart = new Date(ci);
        shiftStart.setUTCHours(sh, sm, 0, 0);
        const graceMs = (existing.shift_grace_minutes || 15) * 60_000;
        if (ci.getTime() > shiftStart.getTime() + graceMs) {
          nextStatus = 'late';
        }
      }
    } else if (decision === 'approve_official') {
      nextApproval = 'approved';
      nextStatus = 'present';
      if (existing.check_in) {
        finalCheckIn = applyOfficialShiftTime(existing.check_in, existing.shift_start_time || '08:30', rules.timezone_offset_minutes);
      }
    }

    ctx.db
      .prepare(`
        UPDATE attendance
        SET check_in = ?, status = ?, approval_status = ?, reviewed_by = ?, review_note = ?, reviewed_at = ?
        WHERE id = ?
      `)
      .run(finalCheckIn, nextStatus, nextApproval, ctx.user.id, reviewNote, now, id);

    createNotification(ctx.db, {
      employeeId: existing.employee_id,
      title: decision === 'reject'
        ? 'تم رفض طلب الحضور المعلّق (تسجيل غياب)'
        : decision === 'approve_official'
          ? 'تم اعتماد حضورك بالوقت الرسمي للوردية'
          : 'تم اعتماد حضورك بالوقت الفعلي',
      body: reviewNote || (decision === 'approve_actual' ? 'تم احتساب وقت حضورك الحقيقي.' : 'تم احتساب الوقت الرسمي.'),
      kind: 'attendance',
      referenceId: id,
    });

    const updated = ctx.db
      .prepare(`
        SELECT a.*, e.full_name AS employee_name, e.job_title, e.avatar_color,
               r.full_name AS reviewer_name
        FROM attendance a
        JOIN employees e ON e.id = a.employee_id
        LEFT JOIN employees r ON r.id = a.reviewed_by
        WHERE a.id = ?
      `)
      .get(id);

    sendJson(ctx.res, 200, {
      record: updated,
      message: decision === 'reject'
        ? 'تم الرفض وتسجيل اليوم كغياب مع إرسال السبب'
        : decision === 'approve_official'
          ? 'تم اعتماد الحضور بالوقت الرسمي للوردية'
          : 'تمت الموافقة واعتماد وقت الحضور الحقيقي',
    });
  });

  router.post('/api/attendance/check-out', requireAuth, async (ctx) => {
    const body = await readJsonBody(ctx.req).catch(() => ({}));
    const today = todayIsoDate();
    const existing = ctx.db
      .prepare('SELECT * FROM attendance WHERE employee_id = ? AND work_date = ?')
      .get(ctx.user.id, today);

    if (!existing || !existing.check_in) {
      throw new HttpError(400, 'يجب تسجيل الحضور أولاً قبل تسجيل الانصراف');
    }
    if (existing.check_out) {
      throw new HttpError(409, 'تم تسجيل انصرافك لهذا اليوم مسبقاً');
    }

    const rules = getAttendanceRules(ctx.db);
    const now = new Date();
    const zone = ctx.db
      .prepare('SELECT * FROM geofence_zones WHERE is_active = 1 ORDER BY id ASC LIMIT 1')
      .get();
    const outsideReason = String(body.outside_reason || '').trim();

    let coLat = null;
    let coLng = null;
    let coDist = null;
    let coWithin = 1;
    if (zone && rules.enforce_checkout_zone && body.lat !== undefined && body.lng !== undefined) {
      coLat = Number(body.lat);
      coLng = Number(body.lng);
      if (isValidCoord(coLat, coLng)) {
        coDist = haversineMeters(coLat, coLng, zone.lat, zone.lng);
        coWithin = coDist <= zone.radius_meters ? 1 : 0;
        if (!coWithin && !outsideReason) {
          throw new HttpError(
            403,
            `أنت خارج نطاق الشركة عند الانصراف (${zone.name}). المسافة: ${coDist} م والمسموح: ${zone.radius_meters} م. اكتب السبب لإرسال طلب انصراف معلّق.`,
            { distance_meters: coDist, radius_meters: zone.radius_meters, pending_required: true, reason_type: 'outside_zone' },
          );
        }
      }
    }

    const isLateOut = isPastLocalTime(now, rules.latest_check_out_time, rules.timezone_offset_minutes);
    if (isLateOut && !outsideReason) {
      throw new HttpError(
        403,
        `تجاوزت أقصى وقت مسموح لتسجيل الانصراف (${rules.latest_check_out_time}). يرجى كتابة السبب لإرساله لموافقة المدير.`,
        { pending_required: true, reason_type: !coWithin ? 'both' : 'late_check_out' },
      );
    }

    let coApproval = 'approved';
    let coReasonType = '';
    if (!coWithin && isLateOut) {
      coApproval = 'pending';
      coReasonType = 'both';
    } else if (!coWithin) {
      coApproval = 'pending';
      coReasonType = 'outside_zone';
    } else if (isLateOut) {
      coApproval = 'pending';
      coReasonType = 'late_check_out';
    }

    const checkInMs = new Date(existing.check_in).getTime();
    const workMinutes = Math.max(0, Math.round((now.getTime() - checkInMs) / 60_000));

    ctx.db
      .prepare(`
        UPDATE attendance
        SET check_out = ?, work_minutes = ?,
            check_out_lat = ?, check_out_lng = ?, check_out_distance_meters = ?,
            check_out_within_zone = ?, check_out_approval_status = ?,
            check_out_outside_reason = ?, check_out_pending_reason_type = ?
        WHERE id = ?
      `)
      .run(
        now.toISOString(), workMinutes,
        coLat, coLng, coDist,
        coWithin, coApproval,
        outsideReason, coReasonType,
        existing.id,
      );

    if (coApproval === 'pending') {
      const label = coReasonType === 'both'
        ? 'خارج النطاق وبعد أقصى وقت للانصراف'
        : coReasonType === 'late_check_out'
          ? `بعد أقصى وقت للانصراف (${rules.latest_check_out_time})`
          : `خارج النطاق عند الانصراف (${coDist} م)`;
      notifyAttendanceReviewers(
        ctx.db,
        ctx.user.id,
        `طلب انصراف معلّق — ${ctx.user.full_name}`,
        `${label} • السبب: ${outsideReason}`,
        existing.id,
      );
    }

    const record = ctx.db.prepare('SELECT * FROM attendance WHERE id = ?').get(existing.id);
    sendJson(ctx.res, 200, {
      record,
      message: coApproval === 'pending'
        ? 'تم تسجيل الانصراف كطلب معلّق بانتظار موافقة المدير.'
        : 'تم تسجيل الانصراف بنجاح',
    });
  });

  function canManageSchedule(user) {
    return user.role === 'admin' || user.role === 'supervisor' || hasPermission(user, 'approve_leaves') || hasPermission(user, 'manage_schedule');
  }

  // Shared Weekly/Monthly Schedule Grid (visible to all company employees; status-only for non-managers)
  router.get('/api/attendance/schedule', requireAuth, (ctx) => {
    const startStr = ctx.query.start_date || todayIsoDate();
    const daysCount = Math.max(1, Math.min(31, Number(ctx.query.days || 7)));
    const startDate = new Date(`${startStr}T00:00:00.000Z`);
    const dates = [];
    for (let i = 0; i < daysCount; i++) {
      const d = new Date(startDate.getTime() + i * 86_400_000);
      dates.push(d.toISOString().slice(0, 10));
    }

    const isMgr = canManageSchedule(ctx.user);
    const employees = ctx.db
      .prepare(`
        SELECT e.id, e.full_name, e.job_title, e.avatar_color, d.name AS department_name
        FROM employees e
        LEFT JOIN departments d ON d.id = e.department_id
        WHERE e.role != 'client' AND e.status != 'inactive'
        ORDER BY e.id ASC
      `)
      .all();

    const minDate = dates[0];
    const maxDate = dates[dates.length - 1];

    const planRows = ctx.db
      .prepare('SELECT employee_id, work_date, plan_status, shift_start, note FROM schedule_plans WHERE work_date >= ? AND work_date <= ?')
      .all(minDate, maxDate);
    const planMap = new Map();
    for (const p of planRows) {
      planMap.set(`${p.employee_id}_${p.work_date}`, p);
    }

    const attRows = ctx.db
      .prepare('SELECT employee_id, work_date, status, notes FROM attendance WHERE work_date >= ? AND work_date <= ?')
      .all(minDate, maxDate);
    const attMap = new Map();
    for (const r of attRows) {
      attMap.set(`${r.employee_id}_${r.work_date}`, r);
    }

    const pendingLeaves = ctx.db
      .prepare("SELECT employee_id, start_date, end_date, selected_dates_json FROM leave_requests WHERE status = 'pending'")
      .all();
    const pendingMap = new Map();
    for (const pl of pendingLeaves) {
      let arr = [];
      try { arr = JSON.parse(pl.selected_dates_json || '[]'); } catch { arr = []; }
      if (Array.isArray(arr) && arr.length > 0) {
        for (const dt of arr) pendingMap.set(`${pl.employee_id}_${dt}`, 'pending_leave');
      } else {
        for (const dt of dates) {
          if (dt >= pl.start_date && dt <= pl.end_date) pendingMap.set(`${pl.employee_id}_${dt}`, 'pending_leave');
        }
      }
    }

    const pendingSchedReqs = ctx.db
      .prepare("SELECT employee_id, request_type, selected_dates_json FROM schedule_requests WHERE status IN ('pending_peer', 'pending_manager')")
      .all();
    for (const sr of pendingSchedReqs) {
      let arr = [];
      try { arr = JSON.parse(sr.selected_dates_json || '[]'); } catch { arr = []; }
      const tag = sr.request_type === 'late' ? 'pending_late' : sr.request_type === 'swap' ? 'pending_swap' : 'pending_leave';
      for (const dt of arr) pendingMap.set(`${sr.employee_id}_${dt}`, tag);
    }

    const rows = employees.map((emp) => {
      const cells = {};
      for (const dt of dates) {
        const key = `${emp.id}_${dt}`;
        const rec = attMap.get(key);
        const plan = planMap.get(key);
        const pend = pendingMap.get(key);
        if (rec) {
          cells[dt] = {
            status: rec.status,
            plan_status: plan?.plan_status || '',
            shift_start: plan?.shift_start || '',
            note: isMgr ? (rec.notes || plan?.note || '') : '',
          };
        } else if (pend) {
          cells[dt] = {
            status: pend,
            plan_status: plan?.plan_status || '',
            shift_start: plan?.shift_start || '',
            note: isMgr ? (plan?.note || '') : '',
          };
        } else if (plan) {
          cells[dt] = {
            status: plan.plan_status,
            plan_status: plan.plan_status,
            shift_start: plan.shift_start || '',
            note: isMgr ? (plan.note || '') : '',
          };
        } else {
          cells[dt] = { status: 'none', plan_status: '', shift_start: '', note: '' };
        }
      }
      return { ...emp, cells };
    });

    sendJson(ctx.res, 200, {
      dates,
      canEdit: isMgr,
      rows,
    });
  });

  router.put('/api/attendance/schedule/cell', requireAuth, async (ctx) => {
    if (!canManageSchedule(ctx.user)) {
      throw new HttpError(403, 'فقط المدير أو من لديه الصلاحية يمكنه تنسيق جدول الحضور والإجازات');
    }
    const body = await readJsonBody(ctx.req);
    requireFields(body, ['employee_id', 'work_date', 'status']);
    const allowed = ['work', 'off', 'late_approved', 'present', 'late', 'absent', 'leave'];
    if (!allowed.includes(body.status)) {
      throw new HttpError(400, 'حالة اليوم غير صالحة');
    }
    const empId = Number(body.employee_id);
    const workDate = String(body.work_date).slice(0, 10);
    const shiftStart = String(body.shift_start || '').trim();
    const note = String(body.note || '').trim();
    const now = nowIso();

    if (['work', 'off', 'late_approved'].includes(body.status)) {
      ctx.db
        .prepare(`
          INSERT INTO schedule_plans (employee_id, work_date, plan_status, shift_start, note, updated_by, updated_at)
          VALUES (?, ?, ?, ?, ?, ?, ?)
          ON CONFLICT(employee_id, work_date) DO UPDATE SET
            plan_status = excluded.plan_status,
            shift_start = excluded.shift_start,
            note = excluded.note,
            updated_by = excluded.updated_by,
            updated_at = excluded.updated_at
        `)
        .run(empId, workDate, body.status, shiftStart, note, ctx.user.id, now);
    } else {
      ctx.db
        .prepare(`
          INSERT INTO attendance (employee_id, work_date, status, work_minutes, within_zone, approval_status, notes)
          VALUES (?, ?, ?, 0, 1, 'approved', ?)
          ON CONFLICT(employee_id, work_date) DO UPDATE SET
            status = excluded.status,
            approval_status = 'approved',
            notes = excluded.notes
        `)
        .run(empId, workDate, body.status, note);

      if (body.status === 'leave' || body.status === 'absent') {
        ctx.db
          .prepare(`
            INSERT INTO schedule_plans (employee_id, work_date, plan_status, shift_start, note, updated_by, updated_at)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(employee_id, work_date) DO UPDATE SET
              plan_status = excluded.plan_status,
              note = excluded.note,
              updated_by = excluded.updated_by,
              updated_at = excluded.updated_at
          `)
          .run(empId, workDate, body.status, shiftStart, note, ctx.user.id, now);
      }
    }

    sendJson(ctx.res, 200, {
      updated: { employee_id: empId, work_date: workDate, status: body.status, shift_start: shiftStart, note },
      message: 'تم تحديث حالة اليوم في الجدول بنجاح',
    });
  });

  // Bulk-fill weekly/monthly schedule for an employee (pick weekly off-days, rest = work)
  router.post('/api/attendance/schedule/bulk-fill', requireAuth, async (ctx) => {
    if (!canManageSchedule(ctx.user)) {
      throw new HttpError(403, 'فقط المدير أو من لديه الصلاحية يمكنه تنسيق الجدول');
    }
    const body = await readJsonBody(ctx.req);
    requireFields(body, ['employee_id', 'start_date', 'days']);
    const empId = Number(body.employee_id);
    const startDate = new Date(`${String(body.start_date).slice(0, 10)}T00:00:00.000Z`);
    const daysCount = Math.max(1, Math.min(31, Number(body.days)));
    const offWeekdays = Array.isArray(body.off_weekdays) ? body.off_weekdays.map(Number) : [5, 6]; // 5=Fri, 6=Sat
    const shiftStart = String(body.shift_start || '09:00').trim();
    const now = nowIso();

    const upsertPlan = ctx.db.prepare(`
      INSERT INTO schedule_plans (employee_id, work_date, plan_status, shift_start, note, updated_by, updated_at)
      VALUES (?, ?, ?, ?, '', ?, ?)
      ON CONFLICT(employee_id, work_date) DO UPDATE SET
        plan_status = excluded.plan_status,
        shift_start = excluded.shift_start,
        updated_by = excluded.updated_by,
        updated_at = excluded.updated_at
    `);

    for (let i = 0; i < daysCount; i++) {
      const d = new Date(startDate.getTime() + i * 86_400_000);
      const iso = d.toISOString().slice(0, 10);
      const isOff = offWeekdays.includes(d.getUTCDay());
      upsertPlan.run(empId, iso, isOff ? 'off' : 'work', isOff ? '' : shiftStart, ctx.user.id, now);
    }

    sendJson(ctx.res, 200, {
      employee_id: empId,
      days_filled: daysCount,
      message: `تم تنسيق ${daysCount} يوماً بنجاح للموظف`,
    });
  });

  // Schedule Requests: leave, late arrival/permission, and swap (peer approval first -> manager approval)
  function formatSchedReq(r) {
    let dates = [];
    try { dates = JSON.parse(r.selected_dates_json || '[]'); } catch { dates = []; }
    return { ...r, selected_dates: Array.isArray(dates) ? dates : [] };
  }

  router.get('/api/attendance/schedule-requests', requireAuth, (ctx) => {
    const isMgr = canManageSchedule(ctx.user);
    const sql = `
      SELECT sr.*,
             e.full_name AS employee_name, e.avatar_color,
             t.full_name AS target_employee_name,
             rv.full_name AS reviewer_name
      FROM schedule_requests sr
      JOIN employees e ON e.id = sr.employee_id
      LEFT JOIN employees t ON t.id = sr.target_employee_id
      LEFT JOIN employees rv ON rv.id = sr.reviewed_by
      ${isMgr ? '' : 'WHERE sr.employee_id = ? OR sr.target_employee_id = ?'}
      ORDER BY
        CASE sr.status WHEN 'pending_peer' THEN 1 WHEN 'pending_manager' THEN 2 WHEN 'approved' THEN 3 ELSE 4 END,
        sr.created_at DESC
    `;
    const rows = isMgr
      ? ctx.db.prepare(sql).all()
      : ctx.db.prepare(sql).all(ctx.user.id, ctx.user.id);
    sendJson(ctx.res, 200, { requests: rows.map(formatSchedReq) });
  });

  router.post('/api/attendance/schedule-requests', requireAuth, async (ctx) => {
    const body = await readJsonBody(ctx.req);
    requireFields(body, ['request_type', 'selected_dates']);
    const reqType = String(body.request_type);
    if (!['leave', 'late', 'swap'].includes(reqType)) {
      throw new HttpError(400, 'نوع الطلب غير صالح');
    }
    const dates = [...new Set((Array.isArray(body.selected_dates) ? body.selected_dates : []).map((d) => String(d).slice(0, 10)).filter(Boolean))].sort();
    if (dates.length === 0) {
      throw new HttpError(400, 'يجب تحديد يوم واحد على الأقل من الجدول');
    }

    const reason = String(body.reason || '').trim();
    const expectedTime = String(body.expected_time || '').trim();
    let targetEmpId = null;
    let swapDate = '';
    let initialStatus = 'pending_manager';

    if (reqType === 'swap') {
      targetEmpId = Number(body.target_employee_id || 0);
      if (!targetEmpId || targetEmpId === ctx.user.id) {
        throw new HttpError(400, 'يجب اختيار زميل آخر لتبديل الإجازة');
      }
      swapDate = String(body.swap_date || dates[0]).slice(0, 10);
      initialStatus = 'pending_peer';
    }

    const info = ctx.db
      .prepare(`
        INSERT INTO schedule_requests
          (employee_id, request_type, selected_dates_json, target_employee_id, swap_date, expected_time, reason, status, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      `)
      .run(ctx.user.id, reqType, JSON.stringify(dates), targetEmpId, swapDate, expectedTime, reason, initialStatus, nowIso());

    const newId = Number(info.lastInsertRowid);
    if (reqType === 'swap') {
      createNotification(ctx.db, {
        employeeId: targetEmpId,
        title: 'طلب تبديل إجازة من زميل',
        body: `${ctx.user.full_name} يطلب تبديل يوم ${dates[0]} مع يوم ${swapDate}`,
        kind: 'leave',
        referenceId: newId,
      });
    } else {
      const managers = ctx.db
        .prepare("SELECT id FROM employees WHERE role IN ('admin', 'supervisor') AND id != ?")
        .all(ctx.user.id);
      const label = reqType === 'late' ? 'طلب تأخر / إذن' : 'طلب إجازة من الجدول';
      for (const m of managers) {
        createNotification(ctx.db, {
          employeeId: m.id,
          title: `${label} — ${ctx.user.full_name}`,
          body: dates.join('، ') + (expectedTime ? ` (${expectedTime})` : ''),
          kind: 'leave',
          referenceId: newId,
        });
      }
    }

    const created = ctx.db
      .prepare(`
        SELECT sr.*, e.full_name AS employee_name, e.avatar_color, t.full_name AS target_employee_name
        FROM schedule_requests sr
        JOIN employees e ON e.id = sr.employee_id
        LEFT JOIN employees t ON t.id = sr.target_employee_id
        WHERE sr.id = ?
      `)
      .get(newId);

    sendJson(ctx.res, 201, { request: formatSchedReq(created) });
  });

  // Colleague approves or rejects a swap request first
  router.patch('/api/attendance/schedule-requests/:id/peer', requireAuth, async (ctx) => {
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM schedule_requests WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'الطلب غير موجود');
    if (existing.request_type !== 'swap' || existing.status !== 'pending_peer') {
      throw new HttpError(409, 'هذا الطلب ليس بانتظار موافقة الزميل');
    }
    if (existing.target_employee_id !== ctx.user.id) {
      throw new HttpError(403, 'فقط الزميل المعني يمكنه الرد على طلب التبديل');
    }

    const body = await readJsonBody(ctx.req);
    requireFields(body, ['decision']);
    if (!['approved', 'rejected'].includes(body.decision)) {
      throw new HttpError(400, 'قرار غير صالح');
    }
    const peerNote = String(body.peer_note || '').trim();
    const nextStatus = body.decision === 'approved' ? 'pending_manager' : 'rejected';

    ctx.db
      .prepare('UPDATE schedule_requests SET status = ?, peer_note = ?, peer_reviewed_at = ? WHERE id = ?')
      .run(nextStatus, peerNote, nowIso(), id);

    if (body.decision === 'approved') {
      const managers = ctx.db
        .prepare("SELECT id FROM employees WHERE role IN ('admin', 'supervisor')")
        .all();
      for (const m of managers) {
        createNotification(ctx.db, {
          employeeId: m.id,
          title: 'طلب تبديل إجازة جاهز لاعتماد الإدارة',
          body: `وافق ${ctx.user.full_name} على التبديل بانتظار موافقتك`,
          kind: 'leave',
          referenceId: id,
        });
      }
      createNotification(ctx.db, {
        employeeId: existing.employee_id,
        title: 'وافق زميلك على طلب التبديل',
        body: 'تم تحويل الطلب إلى المدير للموافقة النهائية.',
        kind: 'leave',
        referenceId: id,
      });
    } else {
      createNotification(ctx.db, {
        employeeId: existing.employee_id,
        title: 'تم رفض طلب التبديل من الزميل',
        body: peerNote || 'اعتذر الزميل عن تبديل اليوم.',
        kind: 'leave',
        referenceId: id,
      });
    }

    const updated = ctx.db
      .prepare(`
        SELECT sr.*, e.full_name AS employee_name, e.avatar_color, t.full_name AS target_employee_name
        FROM schedule_requests sr
        JOIN employees e ON e.id = sr.employee_id
        LEFT JOIN employees t ON t.id = sr.target_employee_id
        WHERE sr.id = ?
      `)
      .get(id);
    sendJson(ctx.res, 200, { request: formatSchedReq(updated) });
  });

  // Manager approves, modifies, or rejects a schedule request (leave, late, or peer-approved swap)
  router.patch('/api/attendance/schedule-requests/:id/review', requireAuth, async (ctx) => {
    if (!canManageSchedule(ctx.user)) {
      throw new HttpError(403, 'فقط المدير أو من لديه الصلاحية يمكنه مراجعة طلبات الجدول');
    }
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM schedule_requests WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'الطلب غير موجود');

    const body = await readJsonBody(ctx.req);
    requireFields(body, ['status']);
    if (!['approved', 'rejected'].includes(body.status)) {
      throw new HttpError(400, 'قرار غير صالح');
    }

    let finalDates = [];
    try { finalDates = JSON.parse(existing.selected_dates_json || '[]'); } catch { finalDates = []; }
    if (body.status === 'approved' && Array.isArray(body.approved_dates) && body.approved_dates.length > 0) {
      finalDates = [...new Set(body.approved_dates.map((d) => String(d).slice(0, 10)).filter(Boolean))].sort();
    }
    const approvedTime = String(body.approved_time || existing.expected_time || '').trim();
    const finalSwapDate = String(body.swap_date || existing.swap_date || '').slice(0, 10);
    const reviewNote = String(body.review_note || '').trim();
    const now = nowIso();

    ctx.db
      .prepare(`
        UPDATE schedule_requests
        SET status = ?, selected_dates_json = ?, approved_time = ?, swap_date = ?,
            reviewed_by = ?, review_note = ?, reviewed_at = ?
        WHERE id = ?
      `)
      .run(body.status, JSON.stringify(finalDates), approvedTime, finalSwapDate, ctx.user.id, reviewNote, now, id);

    if (body.status === 'approved') {
      const upsertPlan = ctx.db.prepare(`
        INSERT INTO schedule_plans (employee_id, work_date, plan_status, shift_start, note, updated_by, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(employee_id, work_date) DO UPDATE SET
          plan_status = excluded.plan_status,
          shift_start = excluded.shift_start,
          note = excluded.note,
          updated_by = excluded.updated_by,
          updated_at = excluded.updated_at
      `);

      if (existing.request_type === 'leave') {
        const upsertAtt = ctx.db.prepare(`
          INSERT INTO attendance (employee_id, work_date, status, work_minutes, within_zone, approval_status, notes)
          VALUES (?, ?, 'leave', 0, 1, 'approved', ?)
          ON CONFLICT(employee_id, work_date) DO UPDATE SET
            status = 'leave', approval_status = 'approved', notes = excluded.notes
        `);
        for (const dt of finalDates) {
          upsertPlan.run(existing.employee_id, dt, 'leave', '', 'إجازة معتمدة', ctx.user.id, now);
          upsertAtt.run(existing.employee_id, dt, 'إجازة معتمدة');
        }
      } else if (existing.request_type === 'late') {
        for (const dt of finalDates) {
          upsertPlan.run(existing.employee_id, dt, 'late_approved', approvedTime, `تأخر معتمد ${approvedTime}`, ctx.user.id, now);
        }
      } else if (existing.request_type === 'swap' && existing.target_employee_id) {
        const reqDay = finalDates[0];
        const colDay = finalSwapDate || reqDay;
        if (reqDay) {
          // Requester works on reqDay and takes off on colDay; colleague takes off on reqDay and works on colDay
          upsertPlan.run(existing.employee_id, reqDay, 'work', '09:00', 'تبديل معتمد', ctx.user.id, now);
          upsertPlan.run(existing.target_employee_id, reqDay, 'off', '', 'تبديل معتمد', ctx.user.id, now);
          upsertPlan.run(existing.employee_id, colDay, 'off', '', 'تبديل معتمد', ctx.user.id, now);
          upsertPlan.run(existing.target_employee_id, colDay, 'work', '09:00', 'تبديل معتمد', ctx.user.id, now);
        }
      }
    }

    const typeAr = existing.request_type === 'late' ? 'طلب التأخر' : existing.request_type === 'swap' ? 'طلب تبديل الإجازة' : 'طلب الإجازة';
    createNotification(ctx.db, {
      employeeId: existing.employee_id,
      title: body.status === 'approved' ? `تمت الموافقة على ${typeAr}` : `تم رفض ${typeAr}`,
      body: reviewNote || finalDates.join('، '),
      kind: 'leave',
      referenceId: id,
    });
    if (existing.request_type === 'swap' && existing.target_employee_id) {
      createNotification(ctx.db, {
        employeeId: existing.target_employee_id,
        title: body.status === 'approved' ? 'تم اعتماد تبديل الإجازة في الجدول' : 'تم رفض طلب تبديل الإجازة من الإدارة',
        body: reviewNote || `${finalDates[0] || ''} ↔ ${finalSwapDate}`,
        kind: 'leave',
        referenceId: id,
      });
    }

    const updated = ctx.db
      .prepare(`
        SELECT sr.*, e.full_name AS employee_name, e.avatar_color,
               t.full_name AS target_employee_name, rv.full_name AS reviewer_name
        FROM schedule_requests sr
        JOIN employees e ON e.id = sr.employee_id
        LEFT JOIN employees t ON t.id = sr.target_employee_id
        LEFT JOIN employees rv ON rv.id = sr.reviewed_by
        WHERE sr.id = ?
      `)
      .get(id);
    sendJson(ctx.res, 200, { request: formatSchedReq(updated) });
  });

  router.get('/api/leaves', requireAuth, (ctx) => {
    const { status } = ctx.query;
    const clauses = [];
    const params = [];

    if (ctx.user.role === 'agent' && !hasPermission(ctx.user, 'approve_leaves')) {
      clauses.push('l.employee_id = ?');
      params.push(ctx.user.id);
    }
    if (status) {
      clauses.push('l.status = ?');
      params.push(status);
    }

    const whereSql = clauses.length ? `WHERE ${clauses.join(' AND ')}` : '';
    const leaves = ctx.db
      .prepare(`
        SELECT l.*, e.full_name AS employee_name, e.job_title, e.avatar_color,
               d.name AS department_name, r.full_name AS reviewer_name
        FROM leave_requests l
        JOIN employees e ON e.id = l.employee_id
        LEFT JOIN departments d ON d.id = e.department_id
        LEFT JOIN employees r ON r.id = l.reviewed_by
        ${whereSql}
        ORDER BY CASE l.status WHEN 'pending' THEN 1 WHEN 'approved' THEN 2 ELSE 3 END, l.created_at DESC
      `)
      .all(...params)
      .map((l) => {
        let dates = [];
        try { dates = JSON.parse(l.selected_dates_json || '[]'); } catch { dates = []; }
        return { ...l, selected_dates: Array.isArray(dates) ? dates : [] };
      });

    sendJson(ctx.res, 200, { leaves });
  });

  router.post('/api/leaves', requireAuth, async (ctx) => {
    const body = await readJsonBody(ctx.req);
    requireFields(body, ['leave_type', 'reason']);

    if (!['annual', 'sick', 'emergency', 'permission'].includes(body.leave_type)) {
      throw new HttpError(400, 'نوع الإجازة غير صالح');
    }

    let selectedDates = Array.isArray(body.selected_dates)
      ? [...new Set(body.selected_dates.map((d) => String(d).slice(0, 10)).filter(Boolean))].sort()
      : [];
    const startDate = selectedDates.length > 0 ? selectedDates[0] : String(body.start_date || todayIsoDate());
    const endDate = selectedDates.length > 0 ? selectedDates[selectedDates.length - 1] : String(body.end_date || startDate);
    if (selectedDates.length === 0) selectedDates = [startDate];

    if (endDate < startDate) {
      throw new HttpError(400, 'تاريخ النهاية يجب أن يكون بعد تاريخ البداية أو مساوياً له');
    }

    const info = ctx.db
      .prepare(`
        INSERT INTO leave_requests
          (employee_id, leave_type, start_date, end_date, selected_dates_json, reason, status, created_at)
        VALUES (?, ?, ?, ?, ?, ?, 'pending', ?)
      `)
      .run(
        ctx.user.id,
        body.leave_type,
        startDate,
        endDate,
        JSON.stringify(selectedDates),
        String(body.reason).trim(),
        nowIso()
      );

    const newId = Number(info.lastInsertRowid);
    const managers = ctx.db
      .prepare("SELECT id FROM employees WHERE role IN ('admin', 'supervisor') AND id != ?")
      .all(ctx.user.id);
    for (const m of managers) {
      createNotification(ctx.db, {
        employeeId: m.id,
        title: 'طلب إجازة جديد بانتظار المراجعة',
        body: `${ctx.user.full_name}: ${selectedDates.join('، ')}`,
        kind: 'leave',
        referenceId: newId,
      });
    }

    const leave = ctx.db
      .prepare(`
        SELECT l.*, e.full_name AS employee_name, d.name AS department_name
        FROM leave_requests l
        JOIN employees e ON e.id = l.employee_id
        LEFT JOIN departments d ON d.id = e.department_id
        WHERE l.id = ?
      `)
      .get(newId);

    sendJson(ctx.res, 201, { leave: { ...leave, selected_dates: selectedDates } });
  });

  router.patch('/api/leaves/:id', requireAuth, requirePermission('approve_leaves'), async (ctx) => {
    const id = Number(ctx.params.id);
    const existing = ctx.db.prepare('SELECT * FROM leave_requests WHERE id = ?').get(id);
    if (!existing) throw new HttpError(404, 'طلب الإجازة غير موجود');

    const body = await readJsonBody(ctx.req);
    requireFields(body, ['status']);
    if (!['approved', 'rejected'].includes(body.status)) {
      throw new HttpError(400, 'قرار المراجعة غير صالح');
    }

    let existingDates = [];
    try { existingDates = JSON.parse(existing.selected_dates_json || '[]'); } catch { existingDates = []; }
    if (!Array.isArray(existingDates) || existingDates.length === 0) {
      existingDates = [existing.start_date];
    }

    let finalDates = existingDates;
    if (body.status === 'approved' && Array.isArray(body.approved_dates) && body.approved_dates.length > 0) {
      finalDates = [...new Set(body.approved_dates.map((d) => String(d).slice(0, 10)).filter(Boolean))].sort();
    }
    const nextStart = finalDates[0] || existing.start_date;
    const nextEnd = finalDates[finalDates.length - 1] || existing.end_date;

    const now = nowIso();
    ctx.db
      .prepare(`
        UPDATE leave_requests
        SET status = ?, start_date = ?, end_date = ?, selected_dates_json = ?,
            reviewed_by = ?, review_note = ?, reviewed_at = ?
        WHERE id = ?
      `)
      .run(
        body.status,
        nextStart,
        nextEnd,
        JSON.stringify(finalDates),
        ctx.user.id,
        String(body.review_note || '').trim(),
        now,
        id
      );

    // Automatically reflect approved leave days inside the shared Attendance & Leave Schedule Grid
    if (body.status === 'approved') {
      const upsertLeave = ctx.db.prepare(`
        INSERT INTO attendance (employee_id, work_date, status, work_minutes, within_zone, approval_status, notes)
        VALUES (?, ?, 'leave', 0, 1, 'approved', ?)
        ON CONFLICT(employee_id, work_date) DO UPDATE SET
          status = 'leave',
          approval_status = 'approved',
          notes = excluded.notes
      `);
      for (const dt of finalDates) {
        upsertLeave.run(existing.employee_id, dt, `إجازة معتمدة`);
      }
    }

    createNotification(ctx.db, {
      employeeId: existing.employee_id,
      title: body.status === 'approved' ? 'تمت الموافقة على طلب الإجازة' : 'تم رفض طلب الإجازة',
      body: body.review_note || `الأيام: ${finalDates.join('، ')}`,
      kind: 'leave',
      referenceId: id,
    });

    const updated = ctx.db
      .prepare(`
        SELECT l.*, e.full_name AS employee_name, r.full_name AS reviewer_name
        FROM leave_requests l
        JOIN employees e ON e.id = l.employee_id
        LEFT JOIN employees r ON r.id = l.reviewed_by
        WHERE l.id = ?
      `)
      .get(id);

    sendJson(ctx.res, 200, { leave: { ...updated, selected_dates: finalDates } });
  });
}
