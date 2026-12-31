import { openDatabase, computeSlaDeadlines } from './database.js';
import { hashPassword } from '../utils/crypto.js';
import { defaultPermissionsForRole } from '../utils/permissions.js';

export function seedDatabase(db) {
  const existing = db.prepare('SELECT COUNT(*) AS cnt FROM employees').get();
  if (existing.cnt > 0) {
    return false;
  }

  // Geofence company zone (Cairo HQ sample)
  db.prepare(`
    INSERT INTO geofence_zones (name, address, lat, lng, radius_meters, is_active, updated_at)
    VALUES (?, ?, ?, ?, ?, 1, ?)
  `).run(
    'المقر الرئيسي للشركة — القاهرة',
    'وسط البلد، ميدان التحرير، مبنى مسار',
    30.0444,
    31.2357,
    250,
    new Date().toISOString()
  );

  const insertDept = db.prepare('INSERT INTO departments (name, description, settings_json) VALUES (?, ?, ?)');
  const deptIds = {
    support: Number(insertDept.run('الدعم الفني والصيانة', 'استقبال وحل بلاغات العملاء والصيانة الميدانية', '{}').lastInsertRowid),
    infra: Number(insertDept.run('الشبكات والبنية التحتية', 'إدارة الخوادم والشبكات والأمن السيبراني', '{}').lastInsertRowid),
    procurement: Number(insertDept.run('المشتريات والمخازن', 'توفير قطع الغيار والمعدات وإدارة المخزون', '{}').lastInsertRowid),
    mgmt: Number(insertDept.run('الإدارة والتشغيل', 'الإشراف العام وإدارة الموارد البشرية', '{}').lastInsertRowid),
    accounting: Number(
      insertDept.run(
        'المحاسبة والمالية',
        'متابعة الحضور والانصراف والرواتب لجميع الموظفين',
        JSON.stringify({
          home_screen: 'attendance',
          view_all_attendance: true,
          view_map: false,
          manage_tasks: false,
          view_evaluations: false,
          manage_internal_requests: true,
          approve_leaves: false,
          manage_employees: false,
          show_leaves: true,
        })
      ).lastInsertRowid
    ),
  };

  const insertShift = db.prepare(
    'INSERT INTO shifts (name, start_time, end_time, grace_minutes) VALUES (?, ?, ?, ?)'
  );
  const shiftIds = {
    morning: Number(insertShift.run('الوردية الصباحية', '08:30', '16:30', 15).lastInsertRowid),
    evening: Number(insertShift.run('الوردية المسائية', '16:00', '00:00', 15).lastInsertRowid),
    night: Number(insertShift.run('وردية المناوبة الليلية', '00:00', '08:00', 10).lastInsertRowid),
  };

  const defaultPassHash = hashPassword('Masar@2026');
  const nowIso = new Date().toISOString();
  const insertEmp = db.prepare(`
    INSERT INTO employees
      (employee_code, full_name, email, phone, password_hash, role, job_title, department_id, shift_id,
       status, avatar_color, current_lat, current_lng, location_updated_at, permissions_json)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
  `);

  const empIds = {
    admin: Number(
      insertEmp.run(
        'MSR-101', 'أحمد المنصور', 'admin@masar.local', '+20 100 111 2201', defaultPassHash,
        'admin', 'مدير تقنية المعلومات والتشغيل', deptIds.mgmt, shiftIds.morning, 'active', '#0F766E',
        30.0445, 31.2356, nowIso, JSON.stringify(defaultPermissionsForRole('admin'))
      ).lastInsertRowid
    ),
    supervisor: Number(
      insertEmp.run(
        'MSR-102', 'سارة العلي', 'supervisor@masar.local', '+20 100 111 2202', defaultPassHash,
        'supervisor', 'مشرفة فريق الدعم والصيانة', deptIds.support, shiftIds.morning, 'active', '#0369A1',
        30.0450, 31.2362, nowIso, JSON.stringify(defaultPermissionsForRole('supervisor'))
      ).lastInsertRowid
    ),
    agent1: Number(
      insertEmp.run(
        'MSR-103', 'خالد إبراهيم', 'agent@masar.local', '+20 100 111 2203', defaultPassHash,
        'agent', 'مهندس دعم فني أول', deptIds.support, shiftIds.morning, 'active', '#7C3AED',
        30.0561, 31.2420, nowIso, JSON.stringify(defaultPermissionsForRole('agent'))
      ).lastInsertRowid
    ),
    agent2: Number(
      insertEmp.run(
        'MSR-104', 'منى حسن', 'mona@masar.local', '+20 100 111 2204', defaultPassHash,
        'agent', 'أخصائية مشتريات ومخازن', deptIds.procurement, shiftIds.morning, 'active', '#BE185D',
        30.0441, 31.2359, nowIso,
        JSON.stringify({ ...defaultPermissionsForRole('agent'), manage_internal_requests: true })
      ).lastInsertRowid
    ),
    agent3: Number(
      insertEmp.run(
        'MSR-105', 'عمر فاروق', 'omar@masar.local', '+20 100 111 2205', defaultPassHash,
        'agent', 'مهندس شبكات ومناوبة', deptIds.infra, shiftIds.evening, 'active', '#B45309',
        30.0620, 31.2485, nowIso, JSON.stringify(defaultPermissionsForRole('agent'))
      ).lastInsertRowid
    ),
    agent4: Number(
      insertEmp.run(
        'MSR-106', 'نور الدين سامي', 'nour@masar.local', '+20 100 111 2206', defaultPassHash,
        'agent', 'فني دعم ميداني', deptIds.support, shiftIds.evening, 'active', '#047857',
        30.0398, 31.2290, nowIso, JSON.stringify(defaultPermissionsForRole('agent'))
      ).lastInsertRowid
    ),
    accountant: Number(
      insertEmp.run(
        'MSR-107', 'محمود الشافعي', 'accountant@masar.local', '+20 100 111 2207', defaultPassHash,
        'agent', 'محاسب مالي ورواتب', deptIds.accounting, shiftIds.morning, 'active', '#0E7490',
        30.0443, 31.2355, nowIso, JSON.stringify(defaultPermissionsForRole('agent'))
      ).lastInsertRowid
    ),
  };

  // Set managers for each department
  db.prepare('UPDATE departments SET manager_id = ? WHERE id = ?').run(empIds.admin, deptIds.mgmt);
  db.prepare('UPDATE departments SET manager_id = ? WHERE id = ?').run(empIds.supervisor, deptIds.support);
  db.prepare('UPDATE departments SET manager_id = ? WHERE id = ?').run(empIds.agent3, deptIds.infra);
  db.prepare('UPDATE departments SET manager_id = ? WHERE id = ?').run(empIds.agent2, deptIds.procurement);
  db.prepare('UPDATE departments SET manager_id = ? WHERE id = ?').run(empIds.accountant, deptIds.accounting);

  const now = Date.now();
  const minsAgo = (m) => new Date(now - m * 60_000);
  const insertTicket = db.prepare(`
    INSERT INTO tickets
      (ticket_number, title, description, category, priority, status, field_status,
       requester_name, requester_contact, client_address, client_lat, client_lng,
       department_id, supervisor_id, assignee_id, assistant_ids_json,
       rejection_reason, transfer_history_json, created_by,
       sla_response_due_at, sla_resolve_due_at,
       first_responded_at, started_trip_at, arrived_at, work_started_at, completed_at, departed_at, resolved_at,
       created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
  `);

  const seedTickets = [
    {
      number: 'TK-2041',
      title: 'توقف خادم البريد الداخلي — فرع وسط البلد',
      desc: 'المستخدمون لا يستطيعون إرسال أو استقبال البريد منذ الساعة التاسعة صباحاً.',
      category: 'شبكات وخوادم',
      priority: 'critical',
      status: 'in_progress',
      fieldStatus: 'work_started',
      requester: 'شركة النيل المالية',
      contact: 'ext 402',
      address: 'شارع طلعت حرب، وسط البلد',
      lat: 30.0628,
      lng: 31.2492,
      dept: deptIds.infra,
      supervisor: empIds.supervisor,
      assignee: empIds.agent3,
      assistants: [empIds.agent4],
      rejection: '',
      transfers: [],
      created: minsAgo(90),
      responded: minsAgo(75),
      startedTrip: minsAgo(70),
      arrived: minsAgo(50),
      workStarted: minsAgo(45),
      completed: null,
      departed: null,
      resolved: null,
    },
    {
      number: 'TK-2042',
      title: 'صيانة جهاز نقاط البيع — مول التحرير',
      desc: 'توقف قارئ البطاقات بعد تحديث النظام، يحتاج فحص واستبدال الكابل.',
      category: 'أجهزة ومعدات',
      priority: 'high',
      status: 'open',
      fieldStatus: 'arrived',
      requester: 'متجر السلام',
      contact: '01002223344',
      address: 'ميدان رمسيس، القاهرة',
      lat: 30.0575,
      lng: 31.2435,
      dept: deptIds.support,
      supervisor: empIds.supervisor,
      assignee: empIds.agent1,
      assistants: [],
      rejection: '',
      transfers: [],
      created: minsAgo(110),
      responded: minsAgo(95),
      startedTrip: minsAgo(60),
      arrived: minsAgo(15),
      workStarted: null,
      completed: null,
      departed: null,
      resolved: null,
    },
    {
      number: 'TK-2043',
      title: 'تركيب نقطة شبكة لاسلكية إضافية',
      desc: 'توسعة تغطية الإنترنت في الدور الثالث ومراقبة سرعة الاتصال.',
      category: 'شبكات وخوادم',
      priority: 'medium',
      status: 'open',
      fieldStatus: 'assigned',
      requester: 'مجموعة الأمل للاستشارات',
      contact: '01009998877',
      address: 'شارع قصر العيني — قريب من خالد إبراهيم',
      lat: 30.0589,
      lng: 31.2401,
      dept: deptIds.support,
      supervisor: empIds.supervisor,
      assignee: null,
      assistants: [],
      rejection: '',
      transfers: [],
      created: minsAgo(35),
      responded: null,
      startedTrip: null,
      arrived: null,
      workStarted: null,
      completed: null,
      departed: null,
      resolved: null,
    },
    {
      number: 'TK-2044',
      title: 'فحص طابعة العقود واستبدال وحدة السحب',
      desc: 'ساحب الورق لا يعمل بشكل مستقر وتم إنهاء الفحص وإصدار التقرير.',
      category: 'أجهزة ومعدات',
      priority: 'medium',
      status: 'resolved',
      fieldStatus: 'departed',
      requester: 'مكتب الشروق القانوني',
      contact: '01223334455',
      address: 'جاردن سيتي، القاهرة',
      lat: 30.0365,
      lng: 31.2310,
      dept: deptIds.support,
      supervisor: empIds.supervisor,
      assignee: empIds.agent1,
      assistants: [],
      rejection: '',
      transfers: [],
      created: minsAgo(520),
      responded: minsAgo(500),
      startedTrip: minsAgo(480),
      arrived: minsAgo(460),
      workStarted: minsAgo(455),
      completed: minsAgo(390),
      departed: minsAgo(380),
      resolved: minsAgo(380),
    },
    {
      number: 'TK-2045',
      title: 'تحديث أنظمة الحماية — فرع الدقي',
      desc: 'مهمة قريبة من الفني نور الدين، بانتظار الإسناد السريع.',
      category: 'أمن المعلومات',
      priority: 'high',
      status: 'open',
      fieldStatus: 'assigned',
      requester: 'المركز الطبي الحديث',
      contact: '01114445566',
      address: 'الدقي — بالقرب من نور الدين سامي',
      lat: 30.0412,
      lng: 31.2268,
      dept: deptIds.infra,
      supervisor: empIds.supervisor,
      assignee: null,
      assistants: [],
      rejection: '',
      transfers: [],
      created: minsAgo(25),
      responded: null,
      startedTrip: null,
      arrived: null,
      workStarted: null,
      completed: null,
      departed: null,
      resolved: null,
    },
  ];

  const ticketIds = [];
  for (const t of seedTickets) {
    const sla = computeSlaDeadlines(t.priority, t.created);
    const id = Number(
      insertTicket.run(
        t.number, t.title, t.desc, t.category, t.priority, t.status, t.fieldStatus,
        t.requester, t.contact, t.address, t.lat, t.lng,
        t.dept, t.supervisor, t.assignee, JSON.stringify(t.assistants),
        t.rejection, JSON.stringify(t.transfers), empIds.supervisor,
        sla.slaResponseDueAt, sla.slaResolveDueAt,
        t.responded ? t.responded.toISOString() : null,
        t.startedTrip ? t.startedTrip.toISOString() : null,
        t.arrived ? t.arrived.toISOString() : null,
        t.workStarted ? t.workStarted.toISOString() : null,
        t.completed ? t.completed.toISOString() : null,
        t.departed ? t.departed.toISOString() : null,
        t.resolved ? t.resolved.toISOString() : null,
        t.created.toISOString(),
        (t.resolved || t.workStarted || t.arrived || t.created).toISOString()
      ).lastInsertRowid
    );
    ticketIds.push(id);
  }

  // Task notes
  const insertNote = db.prepare(`
    INSERT INTO ticket_notes (ticket_id, author_id, content, is_internal, created_at)
    VALUES (?, ?, ?, ?, ?)
  `);
  insertNote.run(ticketIds[0], empIds.agent3, 'تم فحص خادم SMTP وجارٍ إعادة ضبط الذاكرة المؤقتة.', 1, minsAgo(35).toISOString());
  insertNote.run(ticketIds[0], empIds.supervisor, 'تم إرسال الفني المساعد نور الدين لدعم الكابلات.', 1, minsAgo(25).toISOString());

  // Per-technician subtasks with checklist points
  const insertSubtask = db.prepare(`
    INSERT INTO ticket_subtasks (ticket_id, assignee_id, title, checklist_json, created_by, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?)
  `);
  insertSubtask.run(
    ticketIds[0],
    empIds.agent3,
    'إصلاح خدمة SMTP والتحقق من الخادم',
    JSON.stringify([
      { id: 1, text: 'فحص سجل أخطاء خادم البريد', done: true, done_at: minsAgo(32).toISOString() },
      { id: 2, text: 'إعادة تشغيل خدمة SMTP وموازنة الذاكرة', done: true, done_at: minsAgo(25).toISOString() },
      { id: 3, text: 'اختبار الإرسال والاستقبال لقسم المالية', done: false, done_at: null },
    ]),
    empIds.supervisor,
    minsAgo(45).toISOString(),
    minsAgo(25).toISOString()
  );
  insertSubtask.run(
    ticketIds[0],
    empIds.agent4,
    'فحص الكابلات ومصدر الطاقة الاحتياطي',
    JSON.stringify([
      { id: 1, text: 'التأكد من توصيلات الشبكة الرئيسية', done: true, done_at: minsAgo(20).toISOString() },
      { id: 2, text: 'قياس جهد وحدة الطاقة الاحتياطية', done: false, done_at: null },
    ]),
    empIds.supervisor,
    minsAgo(40).toISOString(),
    minsAgo(20).toISOString()
  );

  // Task report sample
  db.prepare(`
    INSERT INTO task_reports (ticket_id, author_id, summary, parts_used, recommendations, duration_minutes, client_status, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
  `).run(
    ticketIds[3],
    empIds.agent1,
    'تم استبدال بكرة سحب الورق وتنظيف المسار الداخلي واختبار 30 صفحة بنجاح.',
    'بكرة سحب ورق أصلية × 1',
    'تنظيف دوري للطابعة كل 3 أشهر.',
    65,
    'راضٍ ومكتمل',
    minsAgo(385).toISOString()
  );

  // Sample task rejection for evaluation view
  db.prepare(`
    INSERT INTO task_rejections (ticket_id, employee_id, supervisor_id, reason, created_at)
    VALUES (?, ?, ?, ?, ?)
  `).run(
    ticketIds[2],
    empIds.agent4,
    empIds.supervisor,
    'تعارض الموعد مع مهمة طارئة سابقة في منطقة أخرى.',
    minsAgo(210).toISOString()
  );

  // Attendance with geofence data
  const today = new Date().toISOString().slice(0, 10);
  const insertAtt = db.prepare(`
    INSERT INTO attendance
      (employee_id, work_date, check_in, check_out, status, work_minutes, check_in_lat, check_in_lng, distance_meters, within_zone, zone_name, notes)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
  `);
  insertAtt.run(empIds.admin, today, `${today}T08:25:00.000Z`, null, 'present', 0, 30.0445, 31.2356, 15, 1, 'المقر الرئيسي للشركة — القاهرة', '');
  insertAtt.run(empIds.supervisor, today, `${today}T08:28:00.000Z`, null, 'present', 0, 30.0448, 31.2359, 49, 1, 'المقر الرئيسي للشركة — القاهرة', '');
  insertAtt.run(empIds.agent1, today, `${today}T08:52:00.000Z`, null, 'late', 0, 30.0451, 31.2361, 86, 1, 'المقر الرئيسي للشركة — القاهرة', 'تأخر 22 دقيقة');
  insertAtt.run(empIds.agent2, today, `${today}T08:30:00.000Z`, null, 'present', 0, 30.0442, 31.2355, 30, 1, 'المقر الرئيسي للشركة — القاهرة', '');
  const d1 = new Date(now - 86_400_000).toISOString().slice(0, 10);
  const d2 = new Date(now - 2 * 86_400_000).toISOString().slice(0, 10);
  insertAtt.run(empIds.agent1, d1, `${d1}T08:27:00.000Z`, `${d1}T16:35:00.000Z`, 'present', 488, 30.0446, 31.2358, 24, 1, 'المقر الرئيسي للشركة — القاهرة', '');
  insertAtt.run(empIds.agent1, d2, `${d2}T08:31:00.000Z`, `${d2}T16:40:00.000Z`, 'present', 489, 30.0443, 31.2354, 31, 1, 'المقر الرئيسي للشركة — القاهرة', '');
  insertAtt.run(empIds.agent3, d1, `${d1}T15:56:00.000Z`, `${d1}T23:58:00.000Z`, 'present', 482, 30.0447, 31.2359, 38, 1, 'المقر الرئيسي للشركة — القاهرة', '');

  // Internal department requests (e.g., spare part from Procurement to Maintenance)
  const insertReq = db.prepare(`
    INSERT INTO internal_requests
      (request_number, title, description, request_type, priority, status, from_department_id, to_department_id,
       created_by, transfer_history_json, resolution_note, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
  `);
  insertReq.run(
    'REQ-301',
    'طلب قطعة غيار: وحدة طاقة Power Supply 650W',
    'مطلوب توفير وحدة طاقة احتياطية لصيانة خادم البريد الرئيسي في التذكرة TK-2041.',
    'spare_part',
    'high',
    'pending',
    deptIds.support,
    deptIds.procurement,
    empIds.supervisor,
    JSON.stringify([]),
    '',
    minsAgo(55).toISOString(),
    minsAgo(55).toISOString()
  );
  insertReq.run(
    'REQ-302',
    'تجهيز 3 أجهزة راوتر للتركيب الميداني',
    'مطلوب تهيئة الإعدادات الأمنية وتمريرها من المخازن إلى فريق الشبكات.',
    'equipment',
    'medium',
    'in_progress',
    deptIds.procurement,
    deptIds.infra,
    empIds.agent2,
    JSON.stringify([
      {
        from: 'الدعم الفني والصيانة',
        to: 'الشبكات والبنية التحتية',
        by: 'أحمد المنصور',
        reason: 'إعداد الأجهزة الأمنية يخص قسم الشبكات',
        at: minsAgo(40).toISOString(),
      },
    ]),
    '',
    minsAgo(150).toISOString(),
    minsAgo(40).toISOString()
  );

  // Leave request
  db.prepare(`
    INSERT INTO leave_requests
      (employee_id, leave_type, start_date, end_date, reason, status, created_at)
    VALUES (?, ?, ?, ?, ?, 'pending', ?)
  `).run(
    empIds.agent1,
    'emergency',
    new Date(now + 4 * 86_400_000).toISOString().slice(0, 10),
    new Date(now + 5 * 86_400_000).toISOString().slice(0, 10),
    'ظرف عائلي طارئ يتطلب التفرغ ليومين',
    minsAgo(120).toISOString()
  );

  // Notifications
  const insertNotif = db.prepare(`
    INSERT INTO notifications (employee_id, title, body, kind, reference_id, is_read, created_at)
    VALUES (?, ?, ?, ?, ?, 0, ?)
  `);
  insertNotif.run(
    empIds.admin,
    'مهمة قريبة من الفني خالد إبراهيم',
    'التذكرة TK-2043 تبعد 0.25 كم فقط عن موقع خالد إبراهيم الحالي.',
    'nearby',
    ticketIds[2],
    minsAgo(20).toISOString()
  );
  insertNotif.run(
    empIds.supervisor,
    'تم رفض مهمة — نور الدين سامي',
    'رفض التذكرة TK-2043. السبب: تعارض الموعد مع مهمة طارئة سابقة.',
    'evaluation',
    ticketIds[2],
    minsAgo(205).toISOString()
  );
  insertNotif.run(
    empIds.admin,
    'طلب داخلي جديد من الصيانة إلى المشتريات',
    'REQ-301: طلب قطعة غيار وحدة طاقة Power Supply 650W.',
    'request',
    1,
    minsAgo(50).toISOString()
  );

  // Demo Client account (شركة النيل المالية)
  const clientEmpInfo = db.prepare(`
    INSERT INTO employees
      (employee_code, full_name, email, phone, password_hash, role, job_title, status, avatar_color, permissions_json)
    VALUES (?, ?, ?, ?, ?, 'client', ?, 'active', '#0284C7', '{}')
  `).run(
    'CLN-201',
    'هشام عبدالحميد',
    'client@masar.local',
    '+20 100 777 8899',
    hashPassword('Masar@2026'),
    'مدير تشغيل شركة النيل المالية'
  );
  const clientEmpId = Number(clientEmpInfo.lastInsertRowid);
  const clientInfo = db.prepare(`
    INSERT INTO clients (employee_id, company_name, branch_count, created_at)
    VALUES (?, ?, 2, ?)
  `).run(clientEmpId, 'شركة النيل المالية', minsAgo(600).toISOString());
  const clientId = Number(clientInfo.lastInsertRowid);

  const b1 = Number(db.prepare(`
    INSERT INTO client_branches (client_id, name, address, lat, lng, created_at)
    VALUES (?, ?, ?, ?, ?, ?)
  `).run(clientId, 'فرع وسط البلد', 'شارع طلعت حرب، القاهرة', 30.0628, 31.2492, minsAgo(600).toISOString()).lastInsertRowid);
  const b2 = Number(db.prepare(`
    INSERT INTO client_branches (client_id, name, address, lat, lng, created_at)
    VALUES (?, ?, ?, ?, ?, ?)
  `).run(clientId, 'فرع المعادي', 'شارع 9، المعادي، القاهرة', 29.9602, 31.2569, minsAgo(600).toISOString()).lastInsertRowid);

  db.prepare(`
    INSERT INTO client_contacts (client_id, branch_id, full_name, phone, role_label, created_at)
    VALUES (?, ?, ?, ?, ?, ?)
  `).run(clientId, b1, 'مصطفى كامل', '+20 100 333 4455', 'مدير فرع وسط البلد', minsAgo(600).toISOString());
  db.prepare(`
    INSERT INTO client_contacts (client_id, branch_id, full_name, phone, role_label, created_at)
    VALUES (?, ?, ?, ?, ?, ?)
  `).run(clientId, b2, 'رانيا محمود', '+20 100 666 7788', 'مسؤولة فرع المعادي', minsAgo(600).toISOString());

  // Sample compressed fault photo expiring in 3 days to demonstrate backup warning
  db.prepare(`
    INSERT INTO task_media
      (ticket_id, client_id, branch_name, uploader_id, file_name, mime_type, size_bytes, base64_data, created_at, expires_at)
    VALUES (?, ?, ?, ?, ?, 'image/jpeg', ?, ?, ?, ?)
  `).run(
    ticketIds[0],
    clientId,
    'فرع وسط البلد',
    clientEmpId,
    'ups_fault_compressed.jpg',
    124800,
    'sample-compressed-jpeg-placeholder',
    minsAgo(60 * 24 * 57).toISOString(),
    new Date(now + 3 * 86_400_000).toISOString()
  );

  // Starter spare parts inventory
  const invCount = db.prepare('SELECT COUNT(*) AS cnt FROM inventory_items').get().cnt;
  if (invCount === 0) {
    const insInv = db.prepare(`
      INSERT INTO inventory_items (sku, name, category, quantity, min_quantity, unit_price, unit_label, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    `);
    const ts = new Date().toISOString();
    insInv.run('SP-PSU-650', 'وحدة طاقة Power Supply 650W', 'قطع غيار خوادم', 2, 3, 1450, 'قطعة', ts);
    insInv.run('SP-CAB-CAT6', 'كابل شبكة Cat6 (لفة 100م)', 'شبكات', 8, 2, 950, 'لفة', ts);
    insInv.run('SP-POS-RDR', 'قارئ بطاقات نقاط البيع POS', 'أجهزة طرفية', 4, 2, 2200, 'جهاز', ts);
    insInv.run('SP-AP-WIFI6', 'نقطة اتصال Wi-Fi 6 داخلية', 'شبكات', 1, 2, 3100, 'جهاز', ts);
    insInv.run('SP-PRT-ROL', 'رول سحب ورق لطابعة العقود', 'صيانة طابعات', 10, 4, 280, 'قطعة', ts);
  }

  return true;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const db = openDatabase();
  const seeded = seedDatabase(db);
  console.log(seeded ? 'تم إنشاء بيانات مسار v2 بنجاح.' : 'البيانات موجودة مسبقاً.');
  db.close();
}
