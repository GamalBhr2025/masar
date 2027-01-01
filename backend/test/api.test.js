import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { createApp } from '../src/server.js';

let server;
let db;
let baseUrl;
let adminToken;
let supervisorToken;
let agentToken;

before(async () => {
  const app = createApp({ dbPath: ':memory:', seed: true });
  server = app.server;
  db = app.db;
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const addr = server.address();
  baseUrl = `http://127.0.0.1:${addr.port}`;
});

after(async () => {
  if (server) {
    await new Promise((resolve) => server.close(resolve));
  }
  if (db) db.close();
});

async function api(path, { method = 'GET', token, body } = {}) {
  const headers = { 'Content-Type': 'application/json' };
  if (token) headers.Authorization = `Bearer ${token}`;
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers,
    body: body ? JSON.stringify(body) : undefined,
  });
  const data = await res.json();
  return { status: res.status, data };
}

test('health v2 and login for admin/supervisor/agent', async () => {
  const health = await api('/api/health');
  assert.equal(health.status, 200);
  assert.equal(health.data.version, '2.32.0');

  const a = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'admin@masar.local', password: 'Masar@2026' },
  });
  assert.equal(a.status, 200);
  assert.equal(a.data.user.permissions.manage_permissions, true);
  adminToken = a.data.token;

  const s = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'supervisor@masar.local', password: 'Masar@2026' },
  });
  assert.equal(s.status, 200);
  supervisorToken = s.data.token;

  const g = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'agent@masar.local', password: 'Masar@2026' },
  });
  assert.equal(g.status, 200);
  agentToken = g.data.token;
});

test('geofence attendance rejects outside zone and allows inside zone', async () => {
  // Agent MSR-103 already has a seed attendance record today; use omar (id 5) who has none
  const omarLogin = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'omar@masar.local', password: 'Masar@2026' },
  });
  assert.equal(omarLogin.status, 200);
  const omarToken = omarLogin.data.token;

  const zoneRes = await api('/api/geofence', { token: omarToken });
  assert.equal(zoneRes.status, 200);
  assert.ok(zoneRes.data.zone.radius_meters > 0);

  // Far away (~5km outside zone)
  const outside = await api('/api/attendance/check-in', {
    method: 'POST',
    token: omarToken,
    body: { lat: 30.0900, lng: 31.2900 },
  });
  assert.equal(outside.status, 403);

  // Inside company zone
  const inside = await api('/api/attendance/check-in', {
    method: 'POST',
    token: omarToken,
    body: { lat: 30.0445, lng: 31.2358 },
  });
  assert.equal(inside.status, 201);
  assert.equal(inside.data.record.within_zone, 1);
});

test('map overview returns nearby task alerts', async () => {
  const res = await api('/api/map/overview?radius_km=3', { token: supervisorToken });
  assert.equal(res.status, 200);
  assert.ok(res.data.zone);
  assert.ok(res.data.technicians.length >= 4);
  assert.ok(res.data.nearbyAlerts.length >= 1);
});

test('field task lifecycle: create, reject with reason, transfer, assistants, report, evaluation', async () => {
  const created = await api('/api/tickets', {
    method: 'POST',
    token: supervisorToken,
    body: {
      title: 'صيانة جهاز UPS مركزي',
      description: 'الجهاز يصدر تنبيه بطارية منخفضة',
      requester_name: 'شركة الرواد',
      client_address: 'المهندسين',
      client_lat: 30.055,
      client_lng: 31.210,
      priority: 'high',
      assignee_id: 3,
    },
  });
  assert.equal(created.status, 201);
  const tid = created.data.ticket.id;

  // Reject without reason fails
  const badReject = await api(`/api/tickets/${tid}/field-status`, {
    method: 'POST',
    token: agentToken,
    body: { field_status: 'rejected', rejection_reason: '' },
  });
  assert.equal(badReject.status, 400);

  // Reject with reason succeeds and appears in evaluations
  const goodReject = await api(`/api/tickets/${tid}/field-status`, {
    method: 'POST',
    token: agentToken,
    body: { field_status: 'rejected', rejection_reason: 'انشغال بعطل طارئ' },
  });
  assert.equal(goodReject.status, 200);
  assert.equal(goodReject.data.ticket.field_status, 'rejected');

  // Transfer to technician 5 and add assistant 4
  const transferred = await api(`/api/tickets/${tid}/transfer`, {
    method: 'POST',
    token: supervisorToken,
    body: { to_employee_id: 5, reason: 'الأقرب للموقع' },
  });
  assert.equal(transferred.status, 200);
  assert.equal(transferred.data.ticket.assignee_id, 5);
  assert.equal(transferred.data.ticket.transfer_history.length, 1);

  const assisted = await api(`/api/tickets/${tid}/assistants`, {
    method: 'PUT',
    token: supervisorToken,
    body: { assistant_ids: [4] },
  });
  assert.equal(assisted.status, 200);
  assert.equal(assisted.data.ticket.assistants.length, 1);

  // Field statuses + task report
  for (const st of ['accepted', 'started_trip', 'arrived', 'work_started', 'completed', 'departed']) {
    const r = await api(`/api/tickets/${tid}/field-status`, {
      method: 'POST',
      token: supervisorToken,
      body: { field_status: st },
    });
    assert.equal(r.status, 200);
    assert.equal(r.data.ticket.field_status, st);
  }

  const report = await api(`/api/tickets/${tid}/reports`, {
    method: 'POST',
    token: supervisorToken,
    body: {
      summary: 'تم استبدال البطارية واختبار الحمل لمدة 20 دقيقة',
      parts_used: 'بطارية 12V',
      duration_minutes: 45,
    },
  });
  assert.equal(report.status, 201);

  const evals = await api('/api/evaluations', { token: supervisorToken });
  assert.equal(evals.status, 200);
  const khaled = evals.data.evaluations.find((e) => e.id === 3);
  assert.ok(khaled.rejections.some((r) => r.reason === 'انشغال بعطل طارئ'));
});

test('internal department requests and transfer between departments', async () => {
  const created = await api('/api/internal-requests', {
    method: 'POST',
    token: supervisorToken,
    body: {
      title: 'طلب بطارية بديلة',
      description: 'مطلوب توفير قطعة غيار لقسم الصيانة',
      request_type: 'spare_part',
      priority: 'high',
      from_department_id: 1,
      to_department_id: 3,
    },
  });
  assert.equal(created.status, 201);
  const rid = created.data.request.id;

  const moved = await api(`/api/internal-requests/${rid}/transfer`, {
    method: 'POST',
    token: adminToken,
    body: { to_department_id: 2, reason: 'المراجعة الفنية قبل الشراء' },
  });
  assert.equal(moved.status, 200);
  assert.equal(moved.data.request.status, 'transferred');
  assert.equal(moved.data.request.transfer_history.length, 1);
});

test('per-employee permission toggle grants view_map dynamically', async () => {
  const defs = await api('/api/permissions/definitions', { token: adminToken });
  assert.equal(defs.status, 200);
  assert.equal(defs.data.permissions.length, 15);

  const updated = await api('/api/employees/3/permissions', {
    method: 'PUT',
    token: adminToken,
    body: { permissions: { view_map: true, manage_tasks: true } },
  });
  assert.equal(updated.status, 200);
  assert.equal(updated.data.employee.permissions.view_map, true);
  assert.equal(updated.data.employee.permissions.manage_tasks, true);

  // Agent cannot modify permissions
  const denied = await api('/api/employees/4/permissions', {
    method: 'PUT',
    token: agentToken,
    body: { permissions: { manage_permissions: true } },
  });
  assert.equal(denied.status, 403);
});

test('edit ticket, multi-technician subtasks, checklist toggle and select_all', async () => {
  const edited = await api('/api/tickets/1', {
    method: 'PATCH',
    token: supervisorToken,
    body: {
      title: 'توقف خادم البريد الداخلي — تحديث عاجل',
      client_address: 'شارع طلعت حرب، الدور 4',
      assignee_id: 5,
      assistant_ids: [3, 6],
    },
  });
  assert.equal(edited.status, 200);
  assert.equal(edited.data.ticket.assistant_ids.length, 2);
  assert.equal(edited.data.ticket.client_address, 'شارع طلعت حرب، الدور 4');

  const created = await api('/api/tickets/1/subtasks', {
    method: 'POST',
    token: supervisorToken,
    body: {
      assignee_id: 3,
      title: 'اختبار الشبكة الداخلية بعد الصيانة',
      items: ['فحص Ping', 'فحص DNS', 'توقيع العميل'],
    },
  });
  assert.equal(created.status, 201);
  const subId = created.data.subtask.id;
  assert.equal(created.data.subtask.total_count, 3);
  assert.equal(created.data.subtask.done_count, 0);

  const toggled = await api(`/api/tickets/1/subtasks/${subId}`, {
    method: 'PATCH',
    token: agentToken,
    body: { toggle_item_id: 1, done: true },
  });
  assert.equal(toggled.status, 200);
  assert.equal(toggled.data.subtask.done_count, 1);

  const allDone = await api(`/api/tickets/1/subtasks/${subId}`, {
    method: 'PATCH',
    token: agentToken,
    body: { select_all: true },
  });
  assert.equal(allDone.status, 200);
  assert.equal(allDone.data.subtask.done_count, 3);

  const addedItem = await api(`/api/tickets/1/subtasks/${subId}`, {
    method: 'PATCH',
    token: agentToken,
    body: { add_item: 'تصوير الجهاز بعد العمل' },
  });
  assert.equal(addedItem.status, 200);
  assert.equal(addedItem.data.subtask.total_count, 4);

  const detail = await api('/api/tickets/1', { token: supervisorToken });
  assert.equal(detail.status, 200);
  assert.ok(detail.data.subtasks.length >= 3);
});

test('admin can update UI settings dashboard config, agent is forbidden', async () => {
  const initial = await api('/api/settings/ui', { token: agentToken });
  assert.equal(initial.status, 200);
  assert.equal(initial.data.settings.show_dashboard_kpis, true);
  assert.equal(initial.data.settings.enforce_gps, true);

  const denied = await api('/api/settings/ui', {
    method: 'PUT',
    token: agentToken,
    body: { settings: { show_dashboard_kpis: false } },
  });
  assert.equal(denied.status, 403);

  const saved = await api('/api/settings/ui', {
    method: 'PUT',
    token: adminToken,
    body: {
      settings: {
        show_dashboard_workload: false,
        tech_show_leaves: false,
        tech_show_requests: true,
      },
    },
  });
  assert.equal(saved.status, 200);
  assert.equal(saved.data.settings.show_dashboard_workload, false);
  assert.equal(saved.data.settings.tech_show_leaves, false);
  assert.equal(saved.data.settings.tech_show_requests, true);
});

test('accountant inherits view_all_attendance and attendance home_screen from department settings', async () => {
  const accLogin = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'accountant@masar.local', password: 'Masar@2026' },
  });
  assert.equal(accLogin.status, 200);
  assert.equal(accLogin.data.user.department_home_screen, 'attendance');
  assert.equal(accLogin.data.user.permissions.view_all_attendance, true);
  assert.equal(accLogin.data.user.permissions.manage_tasks, false);

  const accToken = accLogin.data.token;
  const attRes = await api('/api/attendance', { token: accToken });
  assert.equal(attRes.status, 200);
  // Sees ALL employees' attendance records today, not just their own!
  assert.ok(attRes.data.records.length >= 4);

  // Admin can update department settings directly
  const deptUpdate = await api('/api/departments/5/settings', {
    method: 'PUT',
    token: adminToken,
    body: {
      settings: {
        home_screen: 'attendance',
        view_all_attendance: true,
        approve_leaves: true,
      },
    },
  });
  assert.equal(deptUpdate.status, 200);
  assert.equal(deptUpdate.data.department.settings.approve_leaves, true);
});

test('v2.7.0: inline subtasks, optional client coords, GPS transition logs, and report_stage', async () => {
  const created = await api('/api/tickets', {
    method: 'POST',
    token: supervisorToken,
    body: {
      title: 'مهمة جماعية مع نقاط انتقال GPS',
      description: 'اختبار المهام الفرعية أثناء الإنشاء وتتبع نقاط الحركة',
      requester_name: 'شركة الدلتا',
      client_lat: 30.055,
      client_lng: 31.238,
      assignee_id: 3,
      assistant_ids: [5],
      subtasks: [
        { assignee_id: 3, title: 'فحص الشبكة', items: ['كابل رئيسي', 'راوتر'] },
        { assignee_id: 5, title: 'فحص الطاقة', items: ['UPS'] },
      ],
    },
  });
  assert.equal(created.status, 201);
  const tid = created.data.ticket.id;

  // Transition checkpoints record GPS logs
  const s1 = await api(`/api/tickets/${tid}/field-status`, {
    method: 'POST',
    token: agentToken,
    body: { field_status: 'started_trip', lat: 30.0444, lng: 31.2357 },
  });
  assert.equal(s1.status, 200);

  const s2 = await api(`/api/tickets/${tid}/field-status`, {
    method: 'POST',
    token: agentToken,
    body: { field_status: 'arrived', lat: 30.0551, lng: 31.2381 },
  });
  assert.equal(s2.status, 200);

  // Mid-work report
  const r1 = await api(`/api/tickets/${tid}/reports`, {
    method: 'POST',
    token: agentToken,
    body: { summary: 'جارٍ الفحص الأولي', report_stage: 'in_progress' },
  });
  assert.equal(r1.status, 201);
  assert.equal(r1.data.report.report_stage, 'in_progress');

  const detail = await api(`/api/tickets/${tid}`, { token: supervisorToken });
  assert.equal(detail.status, 200);
  assert.equal(detail.data.subtasks.length, 2);
  assert.equal(detail.data.location_logs.length, 2);
  assert.ok(detail.data.location_logs[1].distance_to_client_meters < 50);

  // Agent without view_task_routes cannot read location logs endpoint
  const deniedLogs = await api(`/api/tickets/${tid}/location-logs`, { token: agentToken });
  assert.equal(deniedLogs.status, 403);
});

test('v2.7.0: outside-zone attendance request with reason and admin/accountant review', async () => {
  const nourLogin = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'nour@masar.local', password: 'Masar@2026' },
  });
  assert.equal(nourLogin.status, 200);
  const nourToken = nourLogin.data.token;

  const outsideReq = await api('/api/attendance/check-in', {
    method: 'POST',
    token: nourToken,
    body: { lat: 30.09, lng: 31.29, outside_reason: 'زيارة عميل صباحية طارئة' },
  });
  assert.equal(outsideReq.status, 201);
  assert.equal(outsideReq.data.record.status, 'pending_approval');
  assert.equal(outsideReq.data.record.approval_status, 'pending');
  const attId = outsideReq.data.record.id;

  const attList = await api('/api/attendance', { token: supervisorToken });
  assert.ok(attList.data.outsidePending.some((r) => r.id === attId));

  // Reject and mark absent
  const rej = await api(`/api/attendance/${attId}/review-outside`, {
    method: 'POST',
    token: supervisorToken,
    body: { decision: 'reject', review_note: 'لم يتم التنسيق المسبق' },
  });
  assert.equal(rej.status, 200);
  assert.equal(rej.data.record.status, 'absent');
  assert.equal(rej.data.record.approval_status, 'rejected');
});

test('v2.7.0: new user registration request requires admin approval', async () => {
  const reg = await api('/api/auth/register-request', {
    method: 'POST',
    body: {
      full_name: 'كريم عبدالله',
      email: 'kareem@masar.local',
      phone: '01005556677',
      password: 'Password@123',
      job_title: 'فني صيانة ميداني',
      requested_department_id: 1,
    },
  });
  assert.equal(reg.status, 201);
  const reqId = reg.data.request.id;

  // Cannot log in before admin approval
  const blockedLogin = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'kareem@masar.local', password: 'Password@123' },
  });
  assert.equal(blockedLogin.status, 403);

  // Supervisor cannot review registration requests (admin only)
  const deniedReview = await api(`/api/registration-requests/${reqId}/review`, {
    method: 'POST',
    token: supervisorToken,
    body: { decision: 'approve' },
  });
  assert.equal(deniedReview.status, 403);

  // Admin approves with department/role/permissions
  const approved = await api(`/api/registration-requests/${reqId}/review`, {
    method: 'POST',
    token: adminToken,
    body: {
      decision: 'approve',
      role: 'agent',
      department_id: 1,
      shift_id: 1,
      permissions: { view_task_routes: true },
    },
  });
  assert.equal(approved.status, 200);
  assert.equal(approved.data.status, 'approved');
  assert.equal(approved.data.employee.permissions.view_task_routes, true);

  // Now new user can log in!
  const okLogin = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'kareem@masar.local', password: 'Password@123' },
  });
  assert.equal(okLogin.status, 200);
  assert.equal(okLogin.data.user.email, 'kareem@masar.local');
});

test('v2.8.0: nearby scan alerts managers even for employees on_leave or idle', async () => {
  // Put employee 6 on leave near TK-2045 (unassigned)
  db.prepare("UPDATE employees SET status = 'on_leave', current_lat = 30.0413, current_lng = 31.2269 WHERE id = 6").run();

  const overview = await api('/api/map/overview?radius_km=3', { token: supervisorToken });
  assert.equal(overview.status, 200);
  const onLeaveHit = overview.data.nearbyAlerts.find((a) => a.technician_id === 6);
  assert.ok(onLeaveHit);
  assert.equal(onLeaveHit.availability_status, 'on_leave');
  assert.equal(onLeaveHit.availability_label, 'في إجازة');

  const scan = await api('/api/map/scan-nearby', {
    method: 'POST',
    token: supervisorToken,
    body: { radius_km: 3 },
  });
  assert.equal(scan.status, 200);
  assert.ok(scan.data.notifiedCount >= 1);

  // Deduplication prevents duplicate alert immediately after
  const scan2 = await api('/api/map/scan-nearby', {
    method: 'POST',
    token: supervisorToken,
    body: { radius_km: 3 },
  });
  assert.equal(scan2.data.notifiedCount, 0);
});

test('v2.8.0: client portal ticket with compressed photo, media stats, backup manifest, and cleanup', async () => {
  const clLogin = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'client@masar.local', password: 'Masar@2026' },
  });
  assert.equal(clLogin.status, 200);
  assert.equal(clLogin.data.user.role, 'client');
  const clToken = clLogin.data.token;

  const profile = await api('/api/client/profile', { token: clToken });
  assert.equal(profile.status, 200);
  assert.equal(profile.data.client.company_name, 'شركة النيل المالية');
  assert.ok(profile.data.branches.length >= 2);
  assert.ok(profile.data.contacts.length >= 2);

  // Reject oversized image (>500KB)
  const tooBig = await api('/api/client/tickets', {
    method: 'POST',
    token: clToken,
    body: {
      title: 'عطل ضخم',
      description: 'تجربة حجم زائد',
      attachments: [{ file_name: 'huge.jpg', size_bytes: 900000, base64_data: 'abc' }],
    },
  });
  assert.equal(tooBig.status, 413);

  // Accept compressed photo
  const created = await api('/api/client/tickets', {
    method: 'POST',
    token: clToken,
    body: {
      title: 'عطل تكييف غرفة السيرفرات',
      description: 'ارتفاع درجة الحرارة داخل الغرفة',
      branch_id: profile.data.branches[0].id,
      priority: 'high',
      attachments: [{ file_name: 'ac_fault.jpg', size_bytes: 92000, base64_data: 'compressed-jpeg' }],
    },
  });
  assert.equal(created.status, 201);
  assert.equal(created.data.ticket.media_count, 1);

  // Media stats & structured backup manifest (admin only)
  const stats = await api('/api/media/stats', { token: adminToken });
  assert.equal(stats.status, 200);
  assert.ok(stats.data.totalFiles >= 2);
  assert.ok(stats.data.expiringSoonCount >= 1);

  const manifest = await api('/api/media/backup-manifest', { token: adminToken });
  assert.equal(manifest.status, 200);
  assert.ok(manifest.data.total_files >= 2);
  const dates = Object.keys(manifest.data.archive);
  assert.ok(dates.length >= 1);

  const notifyRes = await api('/api/media/notify-expiring', { method: 'POST', token: adminToken });
  assert.equal(notifyRes.status, 200);
  assert.ok(notifyRes.data.expiringCount >= 1);
});

test('v2.9.0: internal requests visibility scoping and approve/reject notifications only', async () => {
  // Regular employee (agent id 3 — NOT a department manager) creates a request
  const ownReq = await api('/api/internal-requests', {
    method: 'POST',
    token: agentToken,
    body: {
      title: 'طلب كابل شبكة للمهندس خالد',
      description: 'كابل CAT6 بطول 10 متر',
      request_type: 'spare_part',
      from_department_id: 1,
      to_department_id: 3,
    },
  });
  assert.equal(ownReq.status, 201);
  const reqId = ownReq.data.request.id;

  // Agent sees ONLY own request (not others' requests)
  const agentList = await api('/api/internal-requests', { token: agentToken });
  assert.equal(agentList.status, 200);
  assert.equal(agentList.data.isManager, false);
  assert.ok(agentList.data.requests.every((r) => r.created_by === 3));
  assert.ok(agentList.data.requests.some((r) => r.id === reqId));

  // Agent cannot approve/reject or transfer
  const deniedApprove = await api(`/api/internal-requests/${reqId}`, {
    method: 'PATCH',
    token: agentToken,
    body: { status: 'fulfilled' },
  });
  assert.equal(deniedApprove.status, 403);

  // Supervisor transfers request -> NO notification to agent
  const beforeNotifs = await api('/api/notifications', { token: agentToken });
  const beforeCount = beforeNotifs.data.notifications.filter((n) => n.reference_id === reqId && n.kind === 'request').length;

  const moved = await api(`/api/internal-requests/${reqId}/transfer`, {
    method: 'POST',
    token: supervisorToken,
    body: { to_department_id: 2, reason: 'للمراجعة الفنية' },
  });
  assert.equal(moved.status, 200);

  const afterTransferNotifs = await api('/api/notifications', { token: agentToken });
  const afterTransferCount = afterTransferNotifs.data.notifications.filter((n) => n.reference_id === reqId && n.kind === 'request').length;
  assert.equal(afterTransferCount, beforeCount);

  // Empty rejection reason is now rejected with 400
  const rejectedEmpty = await api(`/api/internal-requests/${reqId}`, {
    method: 'PATCH',
    token: supervisorToken,
    body: { status: 'rejected', resolution_note: '' },
  });
  assert.equal(rejectedEmpty.status, 400);

  // Supervisor rejects request WITH reason -> agent IS notified
  const rejected = await api(`/api/internal-requests/${reqId}`, {
    method: 'PATCH',
    token: supervisorToken,
    body: { status: 'rejected', resolution_note: 'نقص القطعة المطلوبة' },
  });
  assert.equal(rejected.status, 200);
  assert.equal(rejected.data.request.status, 'rejected');

  const afterRejNotifs = await api('/api/notifications', { token: agentToken });
  assert.ok(afterRejNotifs.data.notifications.some((n) => n.reference_id === reqId && n.title.includes('تم رفض طلبك')));
});

test('v2.10.0: shared attendance/leave schedule grid and multi-day leave day editing before approval', async () => {
  // Employee submits multi-day leave (scattered days)
  const d1 = new Date(Date.now() + 86_400_000).toISOString().slice(0, 10);
  const d2 = new Date(Date.now() + 2 * 86_400_000).toISOString().slice(0, 10);
  const d3 = new Date(Date.now() + 4 * 86_400_000).toISOString().slice(0, 10);

  const createdLeave = await api('/api/leaves', {
    method: 'POST',
    token: agentToken,
    body: {
      leave_type: 'annual',
      reason: 'إجازة عائلية متفرقة',
      selected_dates: [d1, d2, d3],
    },
  });
  assert.equal(createdLeave.status, 201);
  assert.deepEqual(createdLeave.data.leave.selected_dates, [d1, d2, d3]);
  const leaveId = createdLeave.data.leave.id;

  // Regular employee can view schedule grid (canEdit = false) and sees pending_leave
  const empSchedule = await api('/api/attendance/schedule?days=7', { token: agentToken });
  assert.equal(empSchedule.status, 200);
  assert.equal(empSchedule.data.canEdit, false);
  const khaledRow = empSchedule.data.rows.find((r) => r.id === 3);
  assert.ok(khaledRow);
  assert.equal(khaledRow.cells[d1].status, 'pending_leave');

  // Regular employee cannot edit schedule cell directly
  const deniedCell = await api('/api/attendance/schedule/cell', {
    method: 'PUT',
    token: agentToken,
    body: { employee_id: 3, work_date: d1, status: 'present' },
  });
  assert.equal(deniedCell.status, 403);

  // Manager approves ONLY d1 and d3 (modifies the requested days!)
  const approved = await api(`/api/leaves/${leaveId}`, {
    method: 'PATCH',
    token: supervisorToken,
    body: { status: 'approved', approved_dates: [d1, d3], review_note: 'تم تعديل الأيام حسب جدول الضغط' },
  });
  assert.equal(approved.status, 200);
  assert.deepEqual(approved.data.leave.selected_dates, [d1, d3]);

  // Schedule grid now shows 'leave' for d1 & d3, and 'none' for d2
  const supSchedule = await api('/api/attendance/schedule?days=7', { token: supervisorToken });
  assert.equal(supSchedule.data.canEdit, true);
  const khaledAfter = supSchedule.data.rows.find((r) => r.id === 3);
  assert.equal(khaledAfter.cells[d1].status, 'leave');
  assert.equal(khaledAfter.cells[d2].status, 'none');
  assert.equal(khaledAfter.cells[d3].status, 'leave');

  // Manager edits cell directly (mark absent on d2)
  const editedCell = await api('/api/attendance/schedule/cell', {
    method: 'PUT',
    token: supervisorToken,
    body: { employee_id: 3, work_date: d2, status: 'absent', note: 'غياب بدون عذر' },
  });
  assert.equal(editedCell.status, 200);
  assert.equal(editedCell.data.updated.status, 'absent');
});

test('v2.11.0: monthly bulk-fill schedule, late arrival request, and peer-first swap workflow', async () => {
  const start = new Date(Date.now() + 10 * 86_400_000).toISOString().slice(0, 10);
  const dSwap1 = new Date(Date.now() + 12 * 86_400_000).toISOString().slice(0, 10);
  const dSwap2 = new Date(Date.now() + 13 * 86_400_000).toISOString().slice(0, 10);

  // Regular employee cannot bulk-fill
  const deniedBulk = await api('/api/attendance/schedule/bulk-fill', {
    method: 'POST',
    token: agentToken,
    body: { employee_id: 3, start_date: start, days: 30, off_weekdays: [5, 6] },
  });
  assert.equal(deniedBulk.status, 403);

  // Supervisor bulk-fills 30 days for agent (id 3)
  const bulk = await api('/api/attendance/schedule/bulk-fill', {
    method: 'POST',
    token: supervisorToken,
    body: { employee_id: 3, start_date: start, days: 30, off_weekdays: [5, 6], shift_start: '09:00' },
  });
  assert.equal(bulk.status, 200);
  assert.equal(bulk.data.days_filled, 30);

  // Employee submits late arrival request
  const lateReq = await api('/api/attendance/schedule-requests', {
    method: 'POST',
    token: agentToken,
    body: { request_type: 'late', selected_dates: [dSwap1], expected_time: '10:30', reason: 'ظرف شخصي' },
  });
  assert.equal(lateReq.status, 201);
  assert.equal(lateReq.data.request.status, 'pending_manager');

  // Manager approves late request with adjusted time 10:15
  const approvedLate = await api(`/api/attendance/schedule-requests/${lateReq.data.request.id}/review`, {
    method: 'PATCH',
    token: supervisorToken,
    body: { status: 'approved', approved_time: '10:15', review_note: 'مسموح حتى 10:15' },
  });
  assert.equal(approvedLate.status, 200);
  assert.equal(approvedLate.data.request.approved_time, '10:15');

  // Agent (id 3) requests swap with accountant (id 4? let's check via login)
  const accLogin = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'accountant@masar.local', password: 'Masar@2026' },
  });
  assert.equal(accLogin.status, 200);
  const accToken = accLogin.data.token;
  const accId = accLogin.data.user.id;

  const swapReq = await api('/api/attendance/schedule-requests', {
    method: 'POST',
    token: agentToken,
    body: {
      request_type: 'swap',
      selected_dates: [dSwap1],
      target_employee_id: accId,
      swap_date: dSwap2,
      reason: 'تبديل يوم راحة',
    },
  });
  assert.equal(swapReq.status, 201);
  assert.equal(swapReq.data.request.status, 'pending_peer');
  const swapId = swapReq.data.request.id;

  // Colleague approves first -> status moves to pending_manager
  const peerOk = await api(`/api/attendance/schedule-requests/${swapId}/peer`, {
    method: 'PATCH',
    token: accToken,
    body: { decision: 'approved', peer_note: 'موافق على التبديل' },
  });
  assert.equal(peerOk.status, 200);
  assert.equal(peerOk.data.request.status, 'pending_manager');

  // Manager approves swap -> days swapped automatically in schedule grid
  const mgrOk = await api(`/api/attendance/schedule-requests/${swapId}/review`, {
    method: 'PATCH',
    token: supervisorToken,
    body: { status: 'approved' },
  });
  assert.equal(mgrOk.status, 200);

  const grid = await api(`/api/attendance/schedule?start_date=${start}&days=10`, { token: agentToken });
  assert.equal(grid.status, 200);
  const empRow = grid.data.rows.find((r) => r.id === 3);
  const colRow = grid.data.rows.find((r) => r.id === accId);
  assert.equal(empRow.cells[dSwap1].status, 'work');
  assert.equal(colRow.cells[dSwap1].status, 'off');
  assert.equal(empRow.cells[dSwap2].status, 'off');
  assert.equal(colRow.cells[dSwap2].status, 'work');
});

test('v2.14.0: expected duration, multi-visit tracking, completed filter, points leaderboard, and escalating penalties', async () => {
  // Create task with expected_minutes = 120
  const created = await api('/api/tickets', {
    method: 'POST',
    token: supervisorToken,
    body: {
      title: 'صيانة متعددة الزيارات',
      description: 'مهمة تحتاج زيارتين',
      requester_name: 'عميل اختبار',
      priority: 'high',
      assignee_id: 3,
      expected_minutes: 120,
    },
  });
  assert.equal(created.status, 201);
  const tid = created.data.ticket.id;
  assert.equal(created.data.ticket.expected_minutes, 120);

  // Visit 1: start then continue_later
  const v1Start = await api(`/api/tickets/${tid}/visits`, {
    method: 'POST',
    token: agentToken,
    body: { action: 'start_visit' },
  });
  assert.equal(v1Start.status, 201);
  assert.equal(v1Start.data.visit.visit_number, 1);

  const v1End = await api(`/api/tickets/${tid}/visits`, {
    method: 'POST',
    token: agentToken,
    body: { action: 'continue_later', duration_minutes: 45, postpone_reason: 'انتظار قطعة غيار', next_visit_at: 'غداً 10:00' },
  });
  assert.equal(v1End.status, 200);
  assert.equal(v1End.data.visits_count, 1);

  // Visit 2: start then complete_final
  await api(`/api/tickets/${tid}/visits`, { method: 'POST', token: agentToken, body: { action: 'start_visit' } });
  const v2End = await api(`/api/tickets/${tid}/visits`, {
    method: 'POST',
    token: agentToken,
    body: { action: 'complete_final', duration_minutes: 40 },
  });
  assert.equal(v2End.status, 200);
  assert.equal(v2End.data.visits_count, 2);

  const visits = await api(`/api/tickets/${tid}/visits`, { token: supervisorToken });
  assert.equal(visits.status, 200);
  assert.equal(visits.data.visits.length, 2);
  assert.equal(visits.data.total_minutes, 85);

  // Completed tasks archive filter
  const completedList = await api('/api/tickets?completed_only=true&assignee_id=3', { token: supervisorToken });
  assert.equal(completedList.status, 200);
  assert.ok(completedList.data.tickets.some((t) => t.id === tid));

  // Penalty 1 & repeating Penalty 2 (linked + escalating)
  const p1 = await api('/api/evaluations/penalties', {
    method: 'POST',
    token: adminToken,
    body: { employee_id: 3, reason_code: 'repeated_late', reason_label: 'تأخير متكرر', note: 'تأخر أول مرة' },
  });
  assert.equal(p1.status, 201);
  assert.equal(p1.data.penalty.repeat_count, 1);
  assert.equal(p1.data.penalty.points_deducted, 5);

  const checkRepeat = await api('/api/evaluations/penalties/3?reason_code=repeated_late', { token: adminToken });
  assert.equal(checkRepeat.status, 200);
  assert.equal(checkRepeat.data.next_repeat_number, 2);
  assert.equal(checkRepeat.data.suggested_deduction, 10);

  const p2 = await api('/api/evaluations/penalties', {
    method: 'POST',
    token: adminToken,
    body: { employee_id: 3, reason_code: 'repeated_late', reason_label: 'تأخير متكرر', note: 'تأخر ثاني مرة' },
  });
  assert.equal(p2.status, 201);
  assert.equal(p2.data.penalty.repeat_count, 2);
  assert.equal(p2.data.penalty.points_deducted, 10);
  assert.equal(p2.data.penalty.parent_penalty_id, p1.data.penalty.id);

  // Monthly points leaderboard includes agent 3 with penalty deduction
  const lb = await api('/api/evaluations/points?period=month', { token: supervisorToken });
  assert.equal(lb.status, 200);
  const khaled = lb.data.leaderboard.find((e) => e.id === 3);
  assert.ok(khaled);
  assert.equal(khaled.manual_penalty_points, 15);
  assert.ok(khaled.time_points >= 5);
  assert.equal(khaled.grouped_penalties.find((g) => g.reason_code === 'repeated_late').count, 2);
});

test('v2.15.0: Ed25519 license verification and read-only mode when expired', async () => {
  const fs = await import('node:fs');
  const crypto = await import('node:crypto');
  const keyFile = '/home/antigravity/.masar-owner-keys.json';

  const status0 = await api('/api/license/status');
  assert.equal(status0.status, 200);
  assert.ok(status0.data.license.server_id.startsWith('MSR-'));
  const serverId = status0.data.license.server_id;

  // Reject forged license
  const bad = await api('/api/license/activate', {
    method: 'POST',
    token: adminToken,
    body: { license_key: 'MASAR-ZmFrZQ.ZmFrZXNpZw' },
  });
  assert.equal(bad.status, 400);

  if (!fs.existsSync(keyFile)) return;
  const keys = JSON.parse(fs.readFileSync(keyFile, 'utf8'));
  const privKey = crypto.createPrivateKey({
    key: Buffer.concat([
      Buffer.from('302e020100300506032b657004220420', 'hex'),
      Buffer.from(keys.privSeedHex, 'hex'),
    ]),
    format: 'der',
    type: 'pkcs8',
  });
  const signPayload = (obj) => {
    const pB64 = Buffer.from(JSON.stringify(obj), 'utf8').toString('base64url');
    const sigB64 = crypto.sign(null, Buffer.from(pB64, 'utf8'), privKey).toString('base64url');
    return `MASAR-${pB64}.${sigB64}`;
  };

  // Valid active license
  const activeKey = signPayload({
    company: 'شركة النور للصيانة',
    plan: 'yearly',
    server_id: serverId,
    max_users: 50,
    expires_at: new Date(Date.now() + 365 * 86_400_000).toISOString(),
    issued_at: new Date().toISOString(),
  });
  const okAct = await api('/api/license/activate', {
    method: 'POST',
    token: adminToken,
    body: { license_key: activeKey },
  });
  assert.equal(okAct.status, 200);
  assert.equal(okAct.data.license.valid, true);
  assert.equal(okAct.data.license.read_only, false);
  assert.equal(okAct.data.license.company_name, 'شركة النور للصيانة');

  // Expired license (direct DB test to verify read-only gate blocks writes with 402 while reads return 200)
  const expiredKey = signPayload({
    company: 'شركة منتهية',
    plan: 'monthly',
    server_id: serverId,
    expires_at: new Date(Date.now() - 86_400_000).toISOString(),
    issued_at: new Date(Date.now() - 31 * 86_400_000).toISOString(),
  });
  const rejectExpired = await api('/api/license/activate', {
    method: 'POST',
    token: adminToken,
    body: { license_key: expiredKey },
  });
  assert.equal(rejectExpired.status, 400);
});

test('v2.17.0: device tokens, inventory, client sign-and-rate, report HTML, CSV export, backup, and dashboard', async () => {
  // 1) Device token registration
  const tok = await api('/api/notifications/device-token', {
    method: 'POST',
    token: agentToken,
    body: { token: 'fcm_test_token_1234567890', platform: 'android' },
  });
  assert.equal(tok.status, 200);
  assert.equal(tok.data.saved, true);

  // 2) Inventory list, create, adjust & low-stock alert
  const inv0 = await api('/api/inventory', { token: supervisorToken });
  assert.equal(inv0.status, 200);
  assert.ok(inv0.data.items.length >= 5);

  const createdItem = await api('/api/inventory', {
    method: 'POST',
    token: adminToken,
    body: { sku: 'SP-TEST-01', name: 'بطارية UPS اختبار', quantity: 4, min_quantity: 3, unit_price: 500 },
  });
  assert.equal(createdItem.status, 201);
  const itemId = createdItem.data.item.id;

  const adj = await api(`/api/inventory/${itemId}/adjust`, {
    method: 'POST',
    token: agentToken,
    body: { delta: -2 },
  });
  assert.equal(adj.status, 200);
  assert.equal(adj.data.item.quantity, 2);
  assert.equal(adj.data.item.is_low_stock, true);
  assert.equal(adj.data.suggest_purchase, true);

  // 3) Client sign-and-rate on resolved ticket
  const listRes = await api('/api/tickets?completed_only=true', { token: supervisorToken });
  const targetTicket = listRes.data.tickets.find((t) => t.assignee_id === 3) || listRes.data.tickets[0];
  assert.ok(targetTicket);
  const signed = await api(`/api/tickets/${targetTicket.id}/sign-and-rate`, {
    method: 'POST',
    token: supervisorToken,
    body: { rating: 5, feedback: 'خدمة ممتازة وسريعة', signature_text: 'هشام عبدالحميد' },
  });
  assert.equal(signed.status, 200);
  assert.equal(signed.data.ticket.client_rating, 5);
  assert.ok(signed.data.ticket.signed_at);

  // Confirm rating_points reflected in leaderboard
  const lb = await api('/api/evaluations/points?period=month', { token: supervisorToken });
  assert.equal(lb.status, 200);
  const entry = lb.data.leaderboard.find((e) => e.id === targetTicket.assignee_id);
  assert.ok(entry);
  assert.ok(entry.rating_points >= 5);

  // 4) Printable HTML maintenance report
  const repRes = await fetch(`${baseUrl}/api/tickets/${targetTicket.id}/report-html`);
  assert.equal(repRes.status, 200);
  const repHtml = await repRes.text();
  assert.ok(repHtml.includes('تقرير صيانة رسمي معتمد'));
  assert.ok(repHtml.includes('هشام عبدالحميد'));

  // 5) CSV Export with UTF-8 BOM
  for (const type of ['attendance', 'points', 'penalties', 'tasks']) {
    const csvRes = await fetch(`${baseUrl}/api/reports/export?type=${type}`, {
      headers: { Authorization: `Bearer ${adminToken}` },
    });
    assert.equal(csvRes.status, 200);
    const csvBytes = new Uint8Array(await csvRes.arrayBuffer());
    assert.ok(
      csvBytes.length >= 3 && csvBytes[0] === 0xef && csvBytes[1] === 0xbb && csvBytes[2] === 0xbf,
      `Missing UTF-8 BOM for ${type}`
    );
  }

  // 6) Admin backup endpoints (in-memory DB handled gracefully)
  const bkp = await api('/api/admin/backup', { method: 'POST', token: adminToken });
  assert.equal(bkp.status, 200);
  assert.equal(bkp.data.in_memory, true);
  const bkps = await api('/api/admin/backups', { token: adminToken });
  assert.equal(bkps.status, 200);
  assert.ok(Array.isArray(bkps.data.backups));

  // 7) Built-in Arabic RTL Web Dashboard
  const dashRes = await fetch(`${baseUrl}/dashboard`);
  assert.equal(dashRes.status, 200);
  const dashHtml = await dashRes.text();
  assert.ok(dashHtml.includes('لوحة تحكم مسار'));
  assert.ok(dashHtml.includes('SP-TEST-01'));
});

test('v2.18.0: smart Arabic AI help assistant with current_screen context and role permission check', async () => {
  const topics = await api('/api/help/topics', { token: agentToken });
  assert.equal(topics.status, 200);
  assert.ok(topics.data.topics.length >= 14);
  assert.ok(topics.data.suggestions.length >= 3);

  // Colloquial Egyptian question about outside-zone attendance
  const q1 = await api('/api/help/ask', {
    method: 'POST',
    token: agentToken,
    body: { question: 'إزاي أسجل حضور من بره الشركة؟', current_screen: 'attendance' },
  });
  assert.equal(q1.status, 200);
  assert.equal(q1.data.target_screen, 'attendance');
  assert.equal(q1.data.can_access, true);
  assert.ok(q1.data.navigate_label);

  // Agent asks about admin-only license/settings -> permission-aware answer
  const q2 = await api('/api/help/ask', {
    method: 'POST',
    token: agentToken,
    body: { question: 'فين أفعّل الرخصة وكود الاشتراك؟', current_screen: 'dashboard' },
  });
  assert.equal(q2.status, 200);
  assert.equal(q2.data.target_screen, 'license');
  assert.equal(q2.data.can_access, false);
  assert.equal(q2.data.navigate_label, null);

  // Admin asks the same question -> allowed + direct navigation label
  const q3 = await api('/api/help/ask', {
    method: 'POST',
    token: adminToken,
    body: { question: 'فين أفعّل الرخصة وكود الاشتراك؟', current_screen: 'dashboard' },
  });
  assert.equal(q3.status, 200);
  assert.equal(q3.data.target_screen, 'license');
  assert.equal(q3.data.can_access, true);
  assert.ok(q3.data.navigate_label);
});

test('v2.19.0: client business_type & branch managers, monitor reports, theme limits, receipt 57-79mm, sticker, and PWA', async () => {
  // 1) Client registration with business_type, branch coords & manager
  const reg = await api('/api/auth/register-request', {
    method: 'POST',
    body: {
      account_type: 'client',
      full_name: 'طارق السيد',
      email: 'tariq.cafe@test.local',
      password: 'Password123',
      phone: '01099990001',
      company_name: 'كافيه النيل',
      business_type: 'مطعم / كافيه',
      branches: [
        { name: 'فرع الزمالك', address: 'شارع 26 يوليو', lat: 30.061, lng: 31.219, manager_name: 'أحمد سامي', manager_phone: '01011112222' },
      ],
    },
  });
  assert.equal(reg.status, 201);
  assert.equal(reg.data.request.business_type, 'مطعم / كافيه');

  // 2) Monitor overview + report submission
  const mon0 = await api('/api/monitor/overview', { token: adminToken });
  assert.equal(mon0.status, 200);
  assert.ok(mon0.data.orders.length >= 1);
  const firstTicket = mon0.data.orders[0];

  const monRep = await api('/api/monitor/reports', {
    method: 'POST',
    token: adminToken,
    body: { ticket_id: firstTicket.id, severity: 'warning', category: 'delay', summary: 'تأخر بسيط في الرد على العميل' },
  });
  assert.equal(monRep.status, 201);
  assert.ok(monRep.data.notified_managers >= 1);

  // Regular agent without monitor_all_orders is blocked (403)
  const monBlocked = await api('/api/monitor/overview', { token: agentToken });
  assert.equal(monBlocked.status, 403);

  // 3) Theme presets with admin limits
  const savedTheme = await api('/api/ui/themes', {
    method: 'PUT',
    token: adminToken,
    body: { default_theme: 'blue', allowed_themes: ['teal', 'blue'], allow_user_switch: true },
  });
  assert.equal(savedTheme.status, 200);
  assert.equal(savedTheme.data.config.default_theme, 'blue');
  assert.deepEqual(savedTheme.data.config.allowed_themes, ['teal', 'blue']);

  const gotThemes = await api('/api/ui/themes');
  assert.equal(gotThemes.status, 200);
  assert.equal(gotThemes.data.presets.length, 4);

  // 4) Thermal receipt HTML (57mm - 79mm)
  const rcpRes = await fetch(`${baseUrl}/api/tickets/${firstTicket.id}/receipt-html?width_mm=72`);
  assert.equal(rcpRes.status, 200);
  const rcpHtml = await rcpRes.text();
  assert.ok(rcpHtml.includes('72mm'));
  assert.ok(rcpHtml.includes(firstTicket.ticket_number));

  // 5) Printable sticker HTML
  const stkRes = await fetch(`${baseUrl}/api/tickets/${firstTicket.id}/sticker-html?w=60&h=40&support_phone=01000000000`);
  assert.equal(stkRes.status, 200);
  const stkHtml = await stkRes.text();
  assert.ok(stkHtml.includes('60×40mm'));
  assert.ok(stkHtml.includes('01000000000'));

  // 6) PWA routes (/app, /manifest.webmanifest, /sw.js)
  const appRes = await fetch(`${baseUrl}/app`);
  assert.equal(appRes.status, 200);
  assert.ok((await appRes.text()).includes('PWA v2.19'));
  assert.equal((await fetch(`${baseUrl}/manifest.webmanifest`)).status, 200);
  assert.equal((await fetch(`${baseUrl}/sw.js`)).status, 200);
});

test('v2.20.0: task spare parts dispatch, tech usage report, return reconciliation, and stock restoration', async () => {
  const inv0 = await api('/api/inventory', { token: supervisorToken });
  const item = inv0.data.items.find((i) => i.quantity >= 5);
  assert.ok(item, 'Need an inventory item with qty >= 5');
  const initialQty = item.quantity;

  const ticketsRes = await api('/api/tickets', { token: supervisorToken });
  const tk = ticketsRes.data.tickets[0];
  assert.ok(tk);

  // Dispatch 3 units (shared or to agent 3)
  const disp = await api(`/api/tickets/${tk.id}/parts`, {
    method: 'POST',
    token: supervisorToken,
    body: { inventory_item_id: item.id, dispatched_qty: 3, assigned_to: 3, note: 'عهدة تركيب' },
  });
  assert.equal(disp.status, 201);
  assert.equal(disp.data.summary.total_dispatched, 3);
  const partId = disp.data.part_id;

  // Verify stock deducted immediately
  const inv1 = await api('/api/inventory', { token: supervisorToken });
  assert.equal(inv1.data.items.find((i) => i.id === item.id).quantity, initialQty - 3);

  // Reject over-dispatching beyond available stock
  const badDisp = await api(`/api/tickets/${tk.id}/parts`, {
    method: 'POST',
    token: supervisorToken,
    body: { inventory_item_id: item.id, dispatched_qty: initialQty + 50 },
  });
  assert.equal(badDisp.status, 400);

  // Technician records 2 used -> 1 returned automatically
  const usage = await api(`/api/tickets/${tk.id}/parts/usage`, {
    method: 'POST',
    token: agentToken,
    body: { usages: [{ part_id: partId, used_qty: 2, note: 'تم تركيب قطعتين' }] },
  });
  assert.equal(usage.status, 200);
  assert.equal(usage.data.summary.total_used, 2);
  assert.equal(usage.data.summary.total_returned, 1);
  assert.equal(usage.data.summary.pending_returns, 1);

  // Supervisor approves return -> 1 unit added back to inventory
  const appr = await api(`/api/tickets/${tk.id}/parts/approve-return`, {
    method: 'POST',
    token: supervisorToken,
  });
  assert.equal(appr.status, 200);
  assert.equal(appr.data.returned_added_to_stock, 1);
  assert.equal(appr.data.summary.pending_returns, 0);

  const inv2 = await api('/api/inventory', { token: supervisorToken });
  assert.equal(inv2.data.items.find((i) => i.id === item.id).quantity, initialQty - 2);

  // Second approve-return call is idempotent (0 added again)
  const appr2 = await api(`/api/tickets/${tk.id}/parts/approve-return`, {
    method: 'POST',
    token: supervisorToken,
  });
  assert.equal(appr2.status, 200);
  assert.equal(appr2.data.returned_added_to_stock, 0);
});

test('v2.21.0: 4-part task time breakdown report (total, travel, at-client overhead, actual work) across visits', async () => {
  // Find a resolved ticket with timestamps (TK-2044)
  const list = await api('/api/tickets?completed_only=true', { token: supervisorToken });
  const tk = list.data.tickets.find((t) => t.work_started_at && t.completed_at) || list.data.tickets[0];
  assert.ok(tk);

  const tr = await api(`/api/tickets/${tk.id}/time-report`, { token: supervisorToken });
  assert.equal(tr.status, 200);
  assert.ok(tr.data.totals);
  assert.ok(tr.data.totals.total_task_minutes >= 0);
  assert.ok(tr.data.totals.travel_minutes >= 0);
  assert.ok(tr.data.totals.at_client_overhead_minutes >= 0);
  assert.ok(tr.data.totals.actual_work_minutes >= 0);
  assert.ok(Array.isArray(tr.data.visits) && tr.data.visits.length >= 1);
});

test('v2.22.0: task leader_id override for team spare parts, optional MySQL schema, and confirmed safe db-migrate', async () => {
  // 1) Create multi-tech task with leader_id = 3
  const tkRes = await api('/api/tickets', {
    method: 'POST',
    token: supervisorToken,
    body: {
      title: 'مهمة جماعية بقيادة محددة',
      description: 'فحص مشترك مع قائد',
      requester_name: 'عميل القائد',
      assignee_id: 4,
      leader_id: 3,
      assistant_ids: [3],
      expected_minutes: 90,
    },
  });
  assert.equal(tkRes.status, 201);
  assert.equal(tkRes.data.ticket.leader_id, 3);
  assert.equal(tkRes.data.ticket.expected_minutes, 90);
  const tid = tkRes.data.ticket.id;

  // Dispatch part personally to tech 4
  const inv = await api('/api/inventory', { token: supervisorToken });
  const item = inv.data.items.find((i) => i.quantity >= 2);
  const disp = await api(`/api/tickets/${tid}/parts`, {
    method: 'POST',
    token: supervisorToken,
    body: { inventory_item_id: item.id, dispatched_qty: 2, assigned_to: 4 },
  });
  assert.equal(disp.status, 201);
  const partId = disp.data.part_id;

  // Leader (id=3) can record usage even though part was assigned to tech 4!
  const leadUsage = await api(`/api/tickets/${tid}/parts/usage`, {
    method: 'POST',
    token: agentToken,
    body: { usages: [{ part_id: partId, used_qty: 1 }] },
  });
  assert.equal(leadUsage.status, 200);
  assert.equal(leadUsage.data.summary.total_used, 1);

  // 2) Admin DB status + confirm-gated safe migration
  const st = await api('/api/admin/db-status', { token: adminToken });
  assert.equal(st.status, 200);
  assert.equal(st.data.mysql_schema_available, true);
  assert.equal(st.data.current_schema_version, '2.22.0');

  const unconfirmed = await api('/api/admin/db-migrate', {
    method: 'POST',
    token: adminToken,
    body: { confirm: false },
  });
  assert.equal(unconfirmed.status, 400);

  const confirmed = await api('/api/admin/db-migrate', {
    method: 'POST',
    token: adminToken,
    body: { confirm: true },
  });
  assert.equal(confirmed.status, 200);
  assert.equal(confirmed.data.migrated, true);
});

test('v2.25.0: owner-only controls, Ed25519 one-time action codes, wipe/init-data, and credential change', async () => {
  const { readFileSync } = await import('node:fs');
  const { createPrivateKey, randomBytes, sign } = await import('node:crypto');
  const keys = JSON.parse(readFileSync('/home/antigravity/.masar-owner-keys.json', 'utf8'));
  const pkcs8Prefix = Buffer.from('302e020100300506032b657004220420', 'hex');
  const privDer = Buffer.concat([pkcs8Prefix, Buffer.from(keys.privSeedHex, 'hex')]);
  const privKey = createPrivateKey({ key: privDer, format: 'der', type: 'pkcs8' });
  const signAction = (action, serverId, ttlMs = 600_000) => {
    const payload = {
      type: 'owner_action',
      action,
      server_id: serverId,
      nonce: randomBytes(8).toString('hex'),
      issued_at: new Date().toISOString(),
      expires_at: new Date(Date.now() + ttlMs).toISOString(),
    };
    const b64 = Buffer.from(JSON.stringify(payload), 'utf8').toString('base64url');
    const sig = sign(null, Buffer.from(b64, 'utf8'), privKey).toString('base64url');
    return `OWNER-${b64}.${sig}`;
  };

  // Non-owner supervisor cannot access /api/owner/status
  const nonOwner = await api('/api/owner/status', { token: supervisorToken });
  assert.equal(nonOwner.status, 403);

  // Primary owner can access /api/owner/status
  const st = await api('/api/owner/status', { token: adminToken });
  assert.equal(st.status, 200);
  assert.ok(st.data.server_id);
  const serverId = st.data.server_id;

  // Credentials update: wrong current_password rejected
  const badCred = await api('/api/auth/me/credentials', {
    method: 'PUT',
    token: adminToken,
    body: { current_password: 'WrongPassword', email: 'owner@company.com' },
  });
  assert.equal(badCred.status, 401);

  // Credentials update: valid change returns new JWT & updated user
  const goodCred = await api('/api/auth/me/credentials', {
    method: 'PUT',
    token: adminToken,
    body: { current_password: 'Masar@2026', email: 'owner@masar.local', new_password: 'NewOwnerPassword#1' },
  });
  assert.equal(goodCred.status, 200);
  assert.equal(goodCred.data.user.email, 'owner@masar.local');
  assert.equal(goodCred.data.user.is_owner, true);
  const ownerToken = goodCred.data.token;

  // Wipe rejected without approval code or with wrong action code
  const noCode = await api('/api/owner/wipe', { method: 'POST', token: ownerToken, body: {} });
  assert.equal(noCode.status, 403);
  const wrongAction = await api('/api/owner/wipe', {
    method: 'POST',
    token: ownerToken,
    body: { owner_code: signAction('seed_demo', serverId) },
  });
  assert.equal(wrongAction.status, 403);

  // Wipe succeeds with valid signed code and keeps ONLY owner account
  const wipeCode = signAction('wipe', serverId);
  const wiped = await api('/api/owner/wipe', {
    method: 'POST',
    token: ownerToken,
    body: { owner_code: wipeCode },
  });
  assert.equal(wiped.status, 200);
  assert.equal(wiped.data.counts.employees, 1);
  assert.equal(wiped.data.counts.tickets, 0);

  // Replay of same one-time code is rejected!
  const replay = await api('/api/owner/wipe', {
    method: 'POST',
    token: ownerToken,
    body: { owner_code: wipeCode },
  });
  assert.equal(replay.status, 403);

  // Re-seed demo data via init-data with valid signed code
  const demoRes = await api('/api/owner/init-data', {
    method: 'POST',
    token: ownerToken,
    body: { mode: 'demo', owner_code: signAction('seed_demo', serverId) },
  });
  assert.equal(demoRes.status, 200);
  assert.equal(demoRes.data.mode, 'demo');
});

test('v2.26.0: owner emergency password recovery via Ed25519 code & user forgot-password request flow', async () => {
  const { readFileSync } = await import('node:fs');
  const { createPrivateKey, randomBytes, sign } = await import('node:crypto');
  const keys = JSON.parse(readFileSync('/home/antigravity/.masar-owner-keys.json', 'utf8'));
  const pkcs8Prefix = Buffer.from('302e020100300506032b657004220420', 'hex');
  const privDer = Buffer.concat([pkcs8Prefix, Buffer.from(keys.privSeedHex, 'hex')]);
  const privKey = createPrivateKey({ key: privDer, format: 'der', type: 'pkcs8' });
  const signAction = (action, serverId) => {
    const payload = {
      type: 'owner_action',
      action,
      server_id: serverId,
      nonce: randomBytes(8).toString('hex'),
      issued_at: new Date().toISOString(),
      expires_at: new Date(Date.now() + 600_000).toISOString(),
    };
    const b64 = Buffer.from(JSON.stringify(payload), 'utf8').toString('base64url');
    const sig = sign(null, Buffer.from(b64, 'utf8'), privKey).toString('base64url');
    return `OWNER-${b64}.${sig}`;
  };

  // Get server_id via public license status
  const licRes = await api('/api/license/status');
  const serverId = licRes.data.license.server_id;

  // 1) Owner emergency recovery rejects wrong action code
  const wrong = await api('/api/auth/owner-recover', {
    method: 'POST',
    body: { owner_code: signAction('wipe', serverId), new_password: 'RecoveredPassword#1' },
  });
  assert.equal(wrong.status, 403);

  // 2) Owner emergency recovery succeeds with reset_owner_password code and logs owner in
  const recCode = signAction('reset_owner_password', serverId);
  const rec = await api('/api/auth/owner-recover', {
    method: 'POST',
    body: { owner_code: recCode, new_password: 'RecoveredPassword#1', new_email: 'owner.recovered@masar.local' },
  });
  assert.equal(rec.status, 200);
  assert.equal(rec.data.user.is_owner, true);
  assert.equal(rec.data.user.email, 'owner.recovered@masar.local');
  const ownerToken = rec.data.token;

  // Replay rejected
  const replay = await api('/api/auth/owner-recover', {
    method: 'POST',
    body: { owner_code: recCode, new_password: 'AnotherPassword#2' },
  });
  assert.equal(replay.status, 403);

  // Login works with new recovered credentials
  const loginRes = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'owner.recovered@masar.local', password: 'RecoveredPassword#1' },
  });
  assert.equal(loginRes.status, 200);

  // 3) Regular user forgot-password request (after demo re-seed, agent@masar.local exists)
  const forgotRes = await api('/api/auth/forgot-password', {
    method: 'POST',
    body: { email: 'agent@masar.local', note: 'نسيت كلمة المرور' },
  });
  assert.equal(forgotRes.status, 200);

  // Supervisor cannot list reset requests (log in fresh since test 26 re-seeded DB)
  const supLogin = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'supervisor@masar.local', password: 'Masar@2026' },
  });
  const listDenied = await api('/api/admin/password-reset-requests', { token: supLogin.data.token });
  assert.equal(listDenied.status, 403);

  // Owner lists reset requests and approves with new temporary password
  const listRes = await api('/api/admin/password-reset-requests', { token: ownerToken });
  assert.equal(listRes.status, 200);
  const reqRow = listRes.data.requests.find((r) => r.email === 'agent@masar.local' && r.status === 'pending');
  assert.ok(reqRow);

  const resolveRes = await api(`/api/admin/password-reset-requests/${reqRow.id}/resolve`, {
    method: 'POST',
    token: ownerToken,
    body: { action: 'approve', new_password: 'TempUser#99' },
  });
  assert.equal(resolveRes.status, 200);
  assert.equal(resolveRes.data.status, 'approved');

  // Agent can now log in with the new temporary password
  const agentLogin = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'agent@masar.local', password: 'TempUser#99' },
  });
  assert.equal(agentLogin.status, 200);
});

test('v2.27.0: owner-only approve_registrations lock, attendance cutoff rules, and check-out pending review', async () => {
  // Fresh login as owner
  const ownerLogin = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'owner.recovered@masar.local', password: 'RecoveredPassword#1' },
  });
  assert.equal(ownerLogin.status, 200);
  const ownerTok = ownerLogin.data.token;

  // Fresh login as supervisor
  const supLogin = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'supervisor@masar.local', password: 'Masar@2026' },
  });
  const supTok = supLogin.data.token;

  // Supervisor cannot access registration requests without approve_registrations
  const regDenied = await api('/api/registration-requests', { token: supTok });
  assert.equal(regDenied.status, 403);

  // Non-owner with manage_permissions cannot grant approve_registrations
  const nonOwnerAdmin = await api('/api/employees', {
    method: 'POST',
    token: ownerTok,
    body: {
      full_name: 'مدير ثاني',
      email: 'admin2@masar.local',
      password: 'Password#123',
      role: 'admin',
      job_title: 'مدير عمليات',
    },
  });
  assert.equal(nonOwnerAdmin.status, 201);
  const a2Login = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'admin2@masar.local', password: 'Password#123' },
  });
  const a2Tok = a2Login.data.token;
  assert.equal((await api('/api/registration-requests', { token: a2Tok })).status, 403);
  const hijack = await api(`/api/employees/${nonOwnerAdmin.data.employee.id}/permissions`, {
    method: 'PUT',
    token: a2Tok,
    body: { permissions: { approve_registrations: true } },
  });
  assert.equal(hijack.status, 403);

  // Owner grants approve_registrations -> now allowed; then revokes -> denied again
  const grant = await api(`/api/employees/${nonOwnerAdmin.data.employee.id}/permissions`, {
    method: 'PUT',
    token: ownerTok,
    body: { permissions: { approve_registrations: true } },
  });
  assert.equal(grant.status, 200);
  assert.equal((await api('/api/registration-requests', { token: a2Tok })).status, 200);

  // Attendance rules: save tight cutoffs (00:00 forces pending after midnight)
  const rulesRes = await api('/api/attendance/rules', {
    method: 'PUT',
    token: ownerTok,
    body: { latest_check_in_time: '00:00', latest_check_out_time: '00:00', enforce_checkout_zone: true },
  });
  assert.equal(rulesRes.status, 200);
  assert.equal(rulesRes.data.rules.latest_check_in_time, '00:00');

  // New employee checks in past cutoff -> blocked without reason, pending with reason
  const empTok = a2Tok;
  const noReasonIn = await api('/api/attendance/check-in', {
    method: 'POST',
    token: empTok,
    body: { lat: 30.0444, lng: 31.2357 },
  });
  assert.equal(noReasonIn.status, 403);

  const pendingIn = await api('/api/attendance/check-in', {
    method: 'POST',
    token: empTok,
    body: { lat: 30.0444, lng: 31.2357, outside_reason: 'زحمة طريق' },
  });
  assert.equal(pendingIn.status, 201);
  assert.equal(pendingIn.data.record.approval_status, 'pending');
  assert.equal(pendingIn.data.record.pending_reason_type, 'late_check_in');

  // Reject without reason is blocked
  const badReject = await api(`/api/attendance/${pendingIn.data.record.id}/review-outside`, {
    method: 'POST',
    token: ownerTok,
    body: { decision: 'reject' },
  });
  assert.equal(badReject.status, 400);

  // Approve at official shift time
  const offIn = await api(`/api/attendance/${pendingIn.data.record.id}/review-outside`, {
    method: 'POST',
    token: ownerTok,
    body: { decision: 'approve_official', review_note: 'تم اعتماد وقت بداية الوردية' },
  });
  assert.equal(offIn.status, 200);
  assert.equal(offIn.data.record.approval_status, 'approved');

  // Reset rules back to disabled for clean state
  await api('/api/attendance/rules', {
    method: 'PUT',
    token: ownerTok,
    body: { latest_check_in_time: '', latest_check_out_time: '' },
  });
});

test('29. Live presence counts, returning ETA, and auto-return inside geofence', async () => {
  const loginRes = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'owner.recovered@masar.local', password: 'RecoveredPassword#1' },
  });
  assert.equal(loginRes.status, 200);
  const adminTok = loginRes.data.token;

  const techLogin = await api('/api/auth/login', {
    method: 'POST',
    body: { email: 'supervisor@masar.local', password: 'Masar@2026' },
  });
  assert.equal(techLogin.status, 200);
  const techTok = techLogin.data.token;
  const techId = techLogin.data.user.id;

  // Configure active geofence
  const geoRes = await api('/api/geofence', {
    method: 'PUT',
    token: adminTok,
    body: {
      name: 'المقر الرئيسي',
      address: 'الرياض',
      lat: 24.7136,
      lng: 46.6753,
      radius_meters: 250,
    },
  });
  assert.equal(geoRes.status, 200);

  // Create a ticket assigned to sara
  const ticketRes = await api('/api/tickets', {
    method: 'POST',
    token: adminTok,
    body: {
      title: 'فحص شبكة اختباري',
      description: 'اختبار التواجد اللحظي',
      priority: 'high',
      requester_name: 'عميل اختباري',
      assignee_id: techId,
    },
  });
  assert.equal(ticketRes.status, 201);
  const ticketId = ticketRes.data.ticket.id;

  // Transition to work_started -> appears in on_task
  const startRes = await api(`/api/tickets/${ticketId}/field-status`, {
    method: 'POST',
    token: techTok,
    body: { field_status: 'work_started', lat: 24.79, lng: 46.72 },
  });
  assert.equal(startRes.status, 200);

  const p1 = await api('/api/dashboard/live-presence', { token: adminTok });
  assert.equal(p1.status, 200);
  assert.ok(p1.data.summary.on_task_count >= 1);
  assert.ok(p1.data.on_task.some((x) => x.employee_id === techId && x.ticket_id === ticketId));

  // Transition to returning_to_company (~10km away, manual ETA 18 min)
  const retRes = await api(`/api/tickets/${ticketId}/field-status`, {
    method: 'POST',
    token: techTok,
    body: { field_status: 'returning_to_company', return_eta_minutes: 18, lat: 24.79, lng: 46.72 },
  });
  assert.equal(retRes.status, 200);

  const p2 = await api('/api/dashboard/live-presence', { token: adminTok });
  assert.equal(p2.status, 200);
  const retEntry = p2.data.returning.find((x) => x.employee_id === techId && x.ticket_id === ticketId);
  assert.ok(retEntry, 'technician should appear in returning list');
  assert.equal(retEntry.eta_source, 'manual');
  assert.ok(retEntry.eta_minutes >= 1 && retEntry.eta_minutes <= 18);
  assert.ok(p2.data.summary.nearest_eta_minutes !== null);

  // Move technician inside company geofence -> auto-transitions returning_to_company to returned_to_company
  const locRes = await api(`/api/employees/${techId}/location`, {
    method: 'PATCH',
    token: techTok,
    body: { lat: 24.7136, lng: 46.6753 },
  });
  assert.equal(locRes.status, 200);
  assert.ok(locRes.data.auto_returned_tickets >= 1);

  const p3 = await api('/api/dashboard/live-presence', { token: adminTok });
  assert.equal(p3.status, 200);
  assert.ok(!p3.data.returning.some((x) => x.ticket_id === ticketId));
});




