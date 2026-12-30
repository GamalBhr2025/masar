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
  assert.equal(health.data.version, '2.0.0');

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
  assert.equal(defs.data.permissions.length, 11);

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
