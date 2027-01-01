import '../models/models.dart';

/// Full offline v2 demo store so every requested feature can be tested
/// directly inside the APK without running a backend server first.
class MasarDemoBackend {
  MasarDemoBackend() {
    _seed();
  }

  Employee? currentUser;
  late GeofenceZone _zone;
  late List<PermissionDefinition> _permDefs;
  late List<Department> _departments;
  late List<Shift> _shifts;
  late List<Employee> _employees;
  late List<Map<String, dynamic>> _tickets;
  late List<Map<String, dynamic>> _notes;
  late List<Map<String, dynamic>> _reports;
  late List<Map<String, dynamic>> _rejections;
  late List<Map<String, dynamic>> _attendance;
  late List<Map<String, dynamic>> _leaves;
  late List<Map<String, dynamic>> _internalRequests;
  late List<Map<String, dynamic>> _notifications;
  late List<Map<String, dynamic>> _subtasks;
  late List<Map<String, dynamic>> _locationLogs;
  late List<Map<String, dynamic>> _registrationRequests;
  Map<String, bool> _uiSettings = Map<String, bool>.from(UiSettings.defaults);

  int _nextTicketId = 6;
  int _nextNoteId = 4;
  int _nextReportId = 2;
  int _nextRejId = 2;
  int _nextSubtaskId = 3;
  int _nextLogId = 3;
  int _nextRegReqId = 2;
  int _nextEmpId = 8;
  int _nextDeptId = 6;
  int _nextReqId = 3;
  int _nextLeaveId = 3;
  int _nextNotifId = 4;

  static Map<String, bool> _defaultsForRole(String role) {
    if (role == 'admin') {
      return {
        'manage_geofence': true,
        'view_all_attendance': true,
        'approve_outside_attendance': true,
        'view_map': true,
        'view_task_routes': true,
        'manage_tasks': true,
        'accept_reject_tasks': true,
        'view_evaluations': true,
        'manage_departments': true,
        'manage_internal_requests': true,
        'approve_leaves': true,
        'manage_employees': true,
        'manage_permissions': true,
      };
    }
    if (role == 'supervisor') {
      return {
        'manage_geofence': false,
        'view_all_attendance': true,
        'approve_outside_attendance': true,
        'view_map': true,
        'view_task_routes': true,
        'manage_tasks': true,
        'accept_reject_tasks': true,
        'view_evaluations': true,
        'manage_departments': false,
        'manage_internal_requests': true,
        'approve_leaves': true,
        'manage_employees': true,
        'manage_permissions': false,
      };
    }
    return {
      'manage_geofence': false,
      'view_all_attendance': false,
      'approve_outside_attendance': false,
      'view_map': false,
      'view_task_routes': false,
      'manage_tasks': false,
      'accept_reject_tasks': true,
      'view_evaluations': false,
      'manage_departments': false,
      'manage_internal_requests': true,
      'approve_leaves': false,
      'manage_employees': false,
      'manage_permissions': false,
    };
  }

  static Map<String, bool> _mergeDeptPermissions(Map<String, bool> base, DepartmentSettings s) {
    final next = Map<String, bool>.from(base);
    if (s.viewAllAttendance) next['view_all_attendance'] = true;
    if (s.approveOutsideAttendance) next['approve_outside_attendance'] = true;
    if (s.viewMap) next['view_map'] = true;
    if (s.viewTaskRoutes) next['view_task_routes'] = true;
    if (s.manageTasks) next['manage_tasks'] = true;
    if (s.viewEvaluations) next['view_evaluations'] = true;
    if (s.manageInternalRequests) next['manage_internal_requests'] = true;
    if (s.approveLeaves) next['approve_leaves'] = true;
    if (s.manageEmployees) next['manage_employees'] = true;
    return next;
  }

  void _seed() {
    final now = DateTime.now();
    String ago(int m) => now.subtract(Duration(minutes: m)).toIso8601String();
    String ahead(int m) => now.add(Duration(minutes: m)).toIso8601String();
    final today = now.toIso8601String().substring(0, 10);
    final nextWeek = now.add(const Duration(days: 5)).toIso8601String().substring(0, 10);

    _zone = const GeofenceZone(
      id: 1,
      name: 'المقر الرئيسي للشركة — القاهرة',
      address: 'وسط البلد، ميدان التحرير، مبنى مسار',
      lat: 30.0444,
      lng: 31.2357,
      radiusMeters: 250,
    );

    _permDefs = const [
      PermissionDefinition(key: 'manage_geofence', label: 'إدارة نطاق الحضور (النطاق الجغرافي)', group: 'الحضور'),
      PermissionDefinition(key: 'view_all_attendance', label: 'الاطلاع على حضور وانصراف جميع المستخدمين', group: 'الحضور'),
      PermissionDefinition(key: 'approve_outside_attendance', label: 'مراجعة والموافقة/الرفض على الحضور خارج النطاق', group: 'الحضور'),
      PermissionDefinition(key: 'view_map', label: 'متابعة خريطة تحركات الفنيين', group: 'الميدان'),
      PermissionDefinition(key: 'view_task_routes', label: 'الاطلاع على سجل نقاط ومسار تحركات الفنيين', group: 'الميدان'),
      PermissionDefinition(key: 'manage_tasks', label: 'إنشاء وتحويل المهام وإسناد المساعدين', group: 'المهام'),
      PermissionDefinition(key: 'accept_reject_tasks', label: 'قبول/رفض المهام وتحديث الحالة والتقارير', group: 'المهام'),
      PermissionDefinition(key: 'view_evaluations', label: 'عرض تقييمات الفنيين وأسباب الرفض', group: 'التقارير'),
      PermissionDefinition(key: 'manage_departments', label: 'إدارة الأقسام وتعيين مديريها', group: 'الإدارة'),
      PermissionDefinition(key: 'manage_internal_requests', label: 'إدارة وتحويل الطلبات الداخلية بين الأقسام', group: 'الطلبات'),
      PermissionDefinition(key: 'approve_leaves', label: 'اعتماد ورفض طلبات الإجازة', group: 'الحضور'),
      PermissionDefinition(key: 'manage_employees', label: 'إضافة وتعديل بيانات الموظفين', group: 'الإدارة'),
      PermissionDefinition(key: 'manage_permissions', label: 'تعديل صلاحيات الموظفين', group: 'الإدارة'),
    ];

    _departments = const [
      Department(
        id: 1,
        name: 'الدعم الفني والصيانة',
        description: 'استقبال وحل بلاغات العملاء والصيانة الميدانية',
        managerId: 2,
        managerName: 'سارة العلي',
        employeeCount: 3,
        openTickets: 2,
        incomingRequests: 0,
      ),
      Department(
        id: 2,
        name: 'الشبكات والبنية التحتية',
        description: 'إدارة الخوادم والشبكات والأمن السيبراني',
        managerId: 5,
        managerName: 'عمر فاروق',
        employeeCount: 1,
        openTickets: 2,
        incomingRequests: 1,
      ),
      Department(
        id: 3,
        name: 'المشتريات والمخازن',
        description: 'توفير قطع الغيار والمعدات وإدارة المخزون',
        managerId: 4,
        managerName: 'منى حسن',
        employeeCount: 1,
        openTickets: 0,
        incomingRequests: 1,
      ),
      Department(
        id: 4,
        name: 'الإدارة والتشغيل',
        description: 'الإشراف العام وإدارة الموارد البشرية',
        managerId: 1,
        managerName: 'أحمد المنصور',
        employeeCount: 1,
        openTickets: 0,
        incomingRequests: 0,
      ),
      Department(
        id: 5,
        name: 'المحاسبة والمالية',
        description: 'مراجعة حضور وانصراف الموظفين والرواتب والتقارير المالية',
        managerId: 7,
        managerName: 'محمود الشافعي',
        employeeCount: 1,
        openTickets: 0,
        incomingRequests: 0,
        settings: DepartmentSettings(
          homeScreen: 'attendance',
          viewAllAttendance: true,
          showLeaves: true,
        ),
      ),
    ];

    _shifts = const [
      Shift(id: 1, name: 'الوردية الصباحية', startTime: '08:30', endTime: '16:30'),
      Shift(id: 2, name: 'الوردية المسائية', startTime: '16:00', endTime: '00:00'),
      Shift(id: 3, name: 'وردية المناوبة الليلية', startTime: '00:00', endTime: '08:00'),
    ];

    _employees = [
      Employee(
        id: 1,
        employeeCode: 'MSR-101',
        fullName: 'أحمد المنصور',
        email: 'admin@masar.local',
        phone: '+20 100 111 2201',
        role: 'admin',
        jobTitle: 'مدير تقنية المعلومات والتشغيل',
        departmentId: 4,
        departmentName: 'الإدارة والتشغيل',
        shiftId: 1,
        shiftName: 'الوردية الصباحية',
        shiftStartTime: '08:30',
        shiftEndTime: '16:30',
        status: 'active',
        avatarColor: '#0F766E',
        currentLat: 30.0445,
        currentLng: 31.2356,
        permissions: _defaultsForRole('admin'),
      ),
      Employee(
        id: 2,
        employeeCode: 'MSR-102',
        fullName: 'سارة العلي',
        email: 'supervisor@masar.local',
        phone: '+20 100 111 2202',
        role: 'supervisor',
        jobTitle: 'مشرفة فريق الدعم والصيانة',
        departmentId: 1,
        departmentName: 'الدعم الفني والصيانة',
        shiftId: 1,
        shiftName: 'الوردية الصباحية',
        shiftStartTime: '08:30',
        shiftEndTime: '16:30',
        status: 'active',
        avatarColor: '#0369A1',
        currentLat: 30.0450,
        currentLng: 31.2362,
        permissions: _defaultsForRole('supervisor'),
      ),
      Employee(
        id: 3,
        employeeCode: 'MSR-103',
        fullName: 'خالد إبراهيم',
        email: 'agent@masar.local',
        phone: '+20 100 111 2203',
        role: 'agent',
        jobTitle: 'مهندس دعم فني أول',
        departmentId: 1,
        departmentName: 'الدعم الفني والصيانة',
        shiftId: 1,
        shiftName: 'الوردية الصباحية',
        shiftStartTime: '08:30',
        shiftEndTime: '16:30',
        status: 'active',
        avatarColor: '#7C3AED',
        activeTickets: 1,
        currentLat: 30.0561,
        currentLng: 31.2420,
        permissions: _defaultsForRole('agent'),
      ),
      Employee(
        id: 4,
        employeeCode: 'MSR-104',
        fullName: 'منى حسن',
        email: 'mona@masar.local',
        phone: '+20 100 111 2204',
        role: 'agent',
        jobTitle: 'مديرة المشتريات والمخازن',
        departmentId: 3,
        departmentName: 'المشتريات والمخازن',
        shiftId: 1,
        shiftName: 'الوردية الصباحية',
        shiftStartTime: '08:30',
        shiftEndTime: '16:30',
        status: 'active',
        avatarColor: '#BE185D',
        currentLat: 30.0441,
        currentLng: 31.2359,
        permissions: _defaultsForRole('agent'),
      ),
      Employee(
        id: 5,
        employeeCode: 'MSR-105',
        fullName: 'عمر فاروق',
        email: 'omar@masar.local',
        phone: '+20 100 111 2205',
        role: 'agent',
        jobTitle: 'مهندس شبكات ومناوبة',
        departmentId: 2,
        departmentName: 'الشبكات والبنية التحتية',
        shiftId: 2,
        shiftName: 'الوردية المسائية',
        shiftStartTime: '16:00',
        shiftEndTime: '00:00',
        status: 'active',
        avatarColor: '#B45309',
        activeTickets: 1,
        currentLat: 30.0620,
        currentLng: 31.2485,
        permissions: _defaultsForRole('agent'),
      ),
      Employee(
        id: 6,
        employeeCode: 'MSR-106',
        fullName: 'نور الدين سامي',
        email: 'nour@masar.local',
        phone: '+20 100 111 2206',
        role: 'agent',
        jobTitle: 'فني دعم ميداني',
        departmentId: 1,
        departmentName: 'الدعم الفني والصيانة',
        shiftId: 2,
        shiftName: 'الوردية المسائية',
        shiftStartTime: '16:00',
        shiftEndTime: '00:00',
        status: 'on_leave',
        avatarColor: '#047857',
        currentLat: 30.0398,
        currentLng: 31.2290,
        permissions: _defaultsForRole('agent'),
      ),
      Employee(
        id: 7,
        employeeCode: 'MSR-107',
        fullName: 'محمود الشافعي',
        email: 'accountant@masar.local',
        phone: '+20 100 111 2207',
        role: 'agent',
        jobTitle: 'محاسب مالي ورواتب',
        departmentId: 5,
        departmentName: 'المحاسبة والمالية',
        shiftId: 1,
        shiftName: 'الوردية الصباحية',
        shiftStartTime: '08:30',
        shiftEndTime: '16:30',
        status: 'active',
        avatarColor: '#0F766E',
        currentLat: 30.0442,
        currentLng: 31.2355,
        permissions: _mergeDeptPermissions(
          _defaultsForRole('agent'),
          const DepartmentSettings(homeScreen: 'attendance', viewAllAttendance: true, showLeaves: true),
        ),
        departmentHomeScreen: 'attendance',
        departmentSettings: const DepartmentSettings(
          homeScreen: 'attendance',
          viewAllAttendance: true,
          showLeaves: true,
        ),
      ),
      Employee(
        id: 8,
        employeeCode: 'CLN-201',
        fullName: 'هشام عبدالحميد',
        email: 'client@masar.local',
        phone: '+20 100 777 8899',
        role: 'client',
        jobTitle: 'مدير تشغيل شركة النيل المالية',
        status: 'active',
        avatarColor: '#0284C7',
        permissions: const {},
      ),
    ];

    _tickets = [
      {
        'id': 1,
        'ticket_number': 'TK-2041',
        'title': 'توقف خادم البريد الداخلي — فرع وسط البلد',
        'description': 'المستخدمون لا يستطيعون إرسال أو استقبال البريد منذ الساعة التاسعة صباحاً.',
        'category': 'شبكات وخوادم',
        'priority': 'critical',
        'status': 'in_progress',
        'field_status': 'work_started',
        'requester_name': 'شركة النيل المالية',
        'requester_contact': 'ext 402',
        'client_address': 'شارع طلعت حرب، وسط البلد',
        'client_lat': 30.0628,
        'client_lng': 31.2492,
        'department_id': 2,
        'department_name': 'الشبكات والبنية التحتية',
        'supervisor_id': 2,
        'supervisor_name': 'سارة العلي',
        'assignee_id': 5,
        'assignee_name': 'عمر فاروق',
        'assignee_color': '#B45309',
        'assistant_ids': [6],
        'rejection_reason': '',
        'transfer_history': <Map<String, dynamic>>[],
        'sla_state': 'at_risk',
        'sla_response_due_at': ago(30),
        'sla_resolve_due_at': ahead(45),
        'resolve_minutes_remaining': 45,
        'notes_count': 2,
        'reports_count': 0,
        'created_at': ago(90),
      },
      {
        'id': 2,
        'ticket_number': 'TK-2042',
        'title': 'صيانة جهاز نقاط البيع — مول التحرير',
        'description': 'توقف قارئ البطاقات بعد تحديث النظام، يحتاج فحص واستبدال الكابل.',
        'category': 'أجهزة ومعدات',
        'priority': 'high',
        'status': 'open',
        'field_status': 'arrived',
        'requester_name': 'متجر السلام',
        'requester_contact': '01002223344',
        'client_address': 'ميدان رمسيس، القاهرة',
        'client_lat': 30.0575,
        'client_lng': 31.2435,
        'department_id': 1,
        'department_name': 'الدعم الفني والصيانة',
        'supervisor_id': 2,
        'supervisor_name': 'سارة العلي',
        'assignee_id': 3,
        'assignee_name': 'خالد إبراهيم',
        'assignee_color': '#7C3AED',
        'assistant_ids': <int>[],
        'rejection_reason': '',
        'transfer_history': <Map<String, dynamic>>[],
        'sla_state': 'on_track',
        'sla_response_due_at': ahead(30),
        'sla_resolve_due_at': ahead(150),
        'resolve_minutes_remaining': 150,
        'notes_count': 0,
        'reports_count': 0,
        'created_at': ago(110),
      },
      {
        'id': 3,
        'ticket_number': 'TK-2043',
        'title': 'تركيب نقطة شبكة لاسلكية إضافية',
        'description': 'توسعة تغطية الإنترنت في الدور الثالث ومراقبة سرعة الاتصال.',
        'category': 'شبكات وخوادم',
        'priority': 'medium',
        'status': 'open',
        'field_status': 'assigned',
        'requester_name': 'مجموعة الأمل للاستشارات',
        'requester_contact': '01009998877',
        'client_address': 'قصر العيني — قريب من خالد إبراهيم',
        'client_lat': 30.0589,
        'client_lng': 31.2401,
        'department_id': 1,
        'department_name': 'الدعم الفني والصيانة',
        'supervisor_id': 2,
        'supervisor_name': 'سارة العلي',
        'assignee_id': null,
        'assignee_name': null,
        'assignee_color': null,
        'assistant_ids': <int>[],
        'rejection_reason': '',
        'transfer_history': <Map<String, dynamic>>[],
        'sla_state': 'on_track',
        'sla_response_due_at': ahead(80),
        'sla_resolve_due_at': ahead(460),
        'resolve_minutes_remaining': 460,
        'notes_count': 1,
        'reports_count': 0,
        'created_at': ago(35),
      },
      {
        'id': 4,
        'ticket_number': 'TK-2044',
        'title': 'فحص طابعة العقود واستبدال وحدة السحب',
        'description': 'ساحب الورق لا يعمل بشكل مستقر وتم إنهاء الفحص وإصدار التقرير.',
        'category': 'أجهزة ومعدات',
        'priority': 'medium',
        'status': 'resolved',
        'field_status': 'departed',
        'requester_name': 'مكتب الشروق القانوني',
        'requester_contact': '01223334455',
        'client_address': 'جاردن سيتي، القاهرة',
        'client_lat': 30.0365,
        'client_lng': 31.2310,
        'department_id': 1,
        'department_name': 'الدعم الفني والصيانة',
        'supervisor_id': 2,
        'supervisor_name': 'سارة العلي',
        'assignee_id': 3,
        'assignee_name': 'خالد إبراهيم',
        'assignee_color': '#7C3AED',
        'assistant_ids': <int>[],
        'rejection_reason': '',
        'transfer_history': <Map<String, dynamic>>[],
        'sla_state': 'on_track',
        'sla_response_due_at': ago(480),
        'sla_resolve_due_at': ahead(120),
        'resolve_minutes_remaining': 0,
        'notes_count': 0,
        'reports_count': 1,
        'created_at': ago(520),
      },
      {
        'id': 5,
        'ticket_number': 'TK-2045',
        'title': 'تحديث أنظمة الحماية — فرع الدقي',
        'description': 'مهمة قريبة من الفني نور الدين، بانتظار الإسناد السريع.',
        'category': 'أمن المعلومات',
        'priority': 'high',
        'status': 'open',
        'field_status': 'assigned',
        'requester_name': 'المركز الطبي الحديث',
        'requester_contact': '01114445566',
        'client_address': 'الدقي — بالقرب من نور الدين سامي',
        'client_lat': 30.0412,
        'client_lng': 31.2268,
        'department_id': 2,
        'department_name': 'الشبكات والبنية التحتية',
        'supervisor_id': 2,
        'supervisor_name': 'سارة العلي',
        'assignee_id': null,
        'assignee_name': null,
        'assignee_color': null,
        'assistant_ids': <int>[],
        'rejection_reason': '',
        'transfer_history': <Map<String, dynamic>>[],
        'sla_state': 'on_track',
        'sla_response_due_at': ahead(20),
        'sla_resolve_due_at': ahead(210),
        'resolve_minutes_remaining': 210,
        'notes_count': 0,
        'reports_count': 0,
        'created_at': ago(25),
      },
    ];

    _notes = [
      {
        'id': 1,
        'ticket_id': 1,
        'content': 'تم فحص خادم SMTP وجارٍ إعادة ضبط الذاكرة المؤقتة.',
        'is_internal': true,
        'author_name': 'عمر فاروق',
        'author_role': 'agent',
        'author_color': '#B45309',
        'created_at': ago(35),
      },
      {
        'id': 2,
        'ticket_id': 1,
        'content': 'تم إرسال الفني المساعد نور الدين لدعم الكابلات.',
        'is_internal': true,
        'author_name': 'سارة العلي',
        'author_role': 'supervisor',
        'author_color': '#0369A1',
        'created_at': ago(25),
      },
      {
        'id': 3,
        'ticket_id': 3,
        'content': 'بانتظار إسناد الفني الأقرب لموقع العميل.',
        'is_internal': true,
        'author_name': 'سارة العلي',
        'author_role': 'supervisor',
        'author_color': '#0369A1',
        'created_at': ago(15),
      },
    ];

    _reports = [
      {
        'id': 1,
        'ticket_id': 4,
        'author_id': 3,
        'author_name': 'خالد إبراهيم',
        'author_color': '#7C3AED',
        'summary': 'تم استبدال بكرة سحب الورق وتنظيف المسار الداخلي واختبار 30 صفحة بنجاح.',
        'parts_used': 'بكرة سحب ورق أصلية × 1',
        'recommendations': 'تنظيف دوري للطابعة كل 3 أشهر.',
        'duration_minutes': 65,
        'client_status': 'راضٍ ومكتمل',
        'created_at': ago(385),
      },
    ];

    _rejections = [
      {
        'id': 1,
        'ticket_id': 3,
        'ticket_number': 'TK-2043',
        'ticket_title': 'تركيب نقطة شبكة لاسلكية إضافية',
        'employee_id': 6,
        'employee_name': 'نور الدين سامي',
        'reason': 'تعارض الموعد مع مهمة طارئة سابقة في منطقة أخرى.',
        'created_at': ago(210),
      },
    ];

    _attendance = [
      {
        'id': 1,
        'employee_id': 2,
        'employee_name': 'سارة العلي',
        'job_title': 'مشرفة فريق الدعم والصيانة',
        'avatar_color': '#0369A1',
        'work_date': today,
        'check_in': '${today}T08:28:00.000Z',
        'check_out': null,
        'status': 'present',
        'work_minutes': 0,
        'distance_meters': 49,
        'within_zone': true,
        'zone_name': _zone.name,
        'notes': '',
      },
      {
        'id': 2,
        'employee_id': 3,
        'employee_name': 'خالد إبراهيم',
        'job_title': 'مهندس دعم فني أول',
        'avatar_color': '#7C3AED',
        'work_date': today,
        'check_in': '${today}T08:52:00.000Z',
        'check_out': null,
        'status': 'late',
        'work_minutes': 0,
        'distance_meters': 86,
        'within_zone': true,
        'zone_name': _zone.name,
        'notes': 'تأخر بسيط',
      },
      {
        'id': 3,
        'employee_id': 4,
        'employee_name': 'منى حسن',
        'job_title': 'مديرة المشتريات والمخازن',
        'avatar_color': '#BE185D',
        'work_date': today,
        'check_in': '${today}T08:30:00.000Z',
        'check_out': null,
        'status': 'present',
        'work_minutes': 0,
        'distance_meters': 30,
        'within_zone': true,
        'zone_name': _zone.name,
        'notes': '',
      },
    ];

    _leaves = [
      {
        'id': 1,
        'employee_id': 3,
        'employee_name': 'خالد إبراهيم',
        'department_name': 'الدعم الفني والصيانة',
        'leave_type': 'emergency',
        'start_date': nextWeek,
        'end_date': nextWeek,
        'reason': 'ظرف عائلي طارئ',
        'status': 'pending',
        'reviewer_name': null,
        'review_note': '',
      },
      {
        'id': 2,
        'employee_id': 4,
        'employee_name': 'منى حسن',
        'department_name': 'المشتريات والمخازن',
        'leave_type': 'permission',
        'start_date': today,
        'end_date': today,
        'reason': 'إذن انصراف مبكر لموعد طبي',
        'status': 'pending',
        'reviewer_name': null,
        'review_note': '',
      },
    ];

    _internalRequests = [
      {
        'id': 1,
        'request_number': 'REQ-301',
        'title': 'طلب قطعة غيار: وحدة طاقة Power Supply 650W',
        'description': 'مطلوب توفير وحدة طاقة احتياطية لصيانة خادم البريد الرئيسي في التذكرة TK-2041.',
        'request_type': 'spare_part',
        'priority': 'high',
        'status': 'pending',
        'from_department_id': 1,
        'from_department_name': 'الدعم الفني والصيانة',
        'to_department_id': 3,
        'to_department_name': 'المشتريات والمخازن',
        'creator_name': 'سارة العلي',
        'transfer_history': <Map<String, dynamic>>[],
        'resolution_note': '',
        'created_at': ago(55),
      },
      {
        'id': 2,
        'request_number': 'REQ-302',
        'title': 'تجهيز 3 أجهزة راوتر للتركيب الميداني',
        'description': 'مطلوب تهيئة الإعدادات الأمنية وتمريرها من المخازن إلى فريق الشبكات.',
        'request_type': 'equipment',
        'priority': 'medium',
        'status': 'in_progress',
        'from_department_id': 3,
        'from_department_name': 'المشتريات والمخازن',
        'to_department_id': 2,
        'to_department_name': 'الشبكات والبنية التحتية',
        'creator_name': 'منى حسن',
        'transfer_history': [
          {
            'from': 'الدعم الفني والصيانة',
            'to': 'الشبكات والبنية التحتية',
            'by': 'أحمد المنصور',
            'reason': 'إعداد الأجهزة الأمنية يخص قسم الشبكات',
            'at': ago(40),
          },
        ],
        'resolution_note': '',
        'created_at': ago(150),
      },
    ];

    _notifications = [
      {
        'id': 1,
        'title': 'مهمة قريبة من الفني خالد إبراهيم',
        'body': 'التذكرة TK-2043 تبعد 0.36 كم فقط عن موقع خالد إبراهيم الحالي.',
        'kind': 'nearby',
        'reference_id': 3,
        'is_read': false,
        'created_at': ago(20),
      },
      {
        'id': 2,
        'title': 'تم رفض مهمة — نور الدين سامي',
        'body': 'رفض التذكرة TK-2043. السبب: تعارض الموعد مع مهمة طارئة سابقة.',
        'kind': 'evaluation',
        'reference_id': 3,
        'is_read': false,
        'created_at': ago(205),
      },
      {
        'id': 3,
        'title': 'طلب داخلي جديد من الصيانة إلى المشتريات',
        'body': 'REQ-301: طلب قطعة غيار وحدة طاقة Power Supply 650W.',
        'kind': 'request',
        'reference_id': 1,
        'is_read': false,
        'created_at': ago(50),
      },
    ];

    _subtasks = [
      {
        'id': 1,
        'ticket_id': 1,
        'assignee_id': 5,
        'assignee_name': 'عمر فاروق',
        'assignee_color': '#B45309',
        'title': 'إصلاح خدمة SMTP والتحقق من الخادم',
        'items': [
          {'id': 1, 'text': 'فحص سجل أخطاء خادم البريد', 'done': true, 'done_at': ago(32)},
          {'id': 2, 'text': 'إعادة تشغيل خدمة SMTP وموازنة الذاكرة', 'done': true, 'done_at': ago(25)},
          {'id': 3, 'text': 'اختبار الإرسال والاستقبال لقسم المالية', 'done': false, 'done_at': null},
        ],
      },
      {
        'id': 2,
        'ticket_id': 1,
        'assignee_id': 6,
        'assignee_name': 'نور الدين سامي',
        'assignee_color': '#047857',
        'title': 'فحص الكابلات ومصدر الطاقة الاحتياطي',
        'items': [
          {'id': 1, 'text': 'التأكد من توصيلات الشبكة الرئيسية', 'done': true, 'done_at': ago(20)},
          {'id': 2, 'text': 'قياس جهد وحدة الطاقة الاحتياطية', 'done': false, 'done_at': null},
        ],
      },
    ];

    _locationLogs = [
      {
        'id': 1,
        'ticket_id': 1,
        'employee_id': 5,
        'employee_name': 'عمر فاروق',
        'employee_color': '#B45309',
        'event_type': 'started_trip',
        'lat': 30.0444,
        'lng': 31.2357,
        'accuracy_meters': 12.0,
        'distance_to_client_meters': 2410,
        'recorded_at': ago(75),
      },
      {
        'id': 2,
        'ticket_id': 1,
        'employee_id': 5,
        'employee_name': 'عمر فاروق',
        'employee_color': '#B45309',
        'event_type': 'arrived',
        'lat': 30.0626,
        'lng': 31.2490,
        'accuracy_meters': 9.0,
        'distance_to_client_meters': 29,
        'recorded_at': ago(50),
      },
    ];

    _registrationRequests = [
      {
        'id': 1,
        'full_name': 'طارق سعيد',
        'email': 'tarek@masar.local',
        'phone': '+20 100 555 8899',
        'job_title': 'فني صيانة ميداني',
        'requested_department_id': 1,
        'requested_department_name': 'الدعم الفني والصيانة',
        'note': 'موظف جديد انضم لفريق وسط البلد',
        'status': 'pending',
        'reviewer_name': null,
        'review_note': '',
        'created_at': ago(65),
      },
    ];
  }

  Ticket _hydrateTicket(Map<String, dynamic> raw) {
    final ids = (raw['assistant_ids'] as List<dynamic>? ?? []).map((e) => e as int).toList();
    final assistants = _employees
        .where((e) => ids.contains(e.id))
        .map((e) => {'id': e.id, 'full_name': e.fullName, 'avatar_color': e.avatarColor})
        .toList();
    return Ticket.fromJson({...raw, 'assistants': assistants});
  }

  Employee loginByEmail(String email) {
    final normalized = email.trim().toLowerCase();
    final found = _employees.firstWhere(
      (e) => e.email.toLowerCase() == normalized,
      orElse: () => _employees.first,
    );
    currentUser = found;
    return found;
  }

  String submitRegistrationRequest(Map<String, dynamic> p) {
    final dept = _departments.where((d) => d.id == p['requested_department_id']).firstOrNull;
    final raw = <String, dynamic>{
      'id': _nextRegReqId++,
      'full_name': (p['full_name'] ?? '').toString().trim(),
      'email': (p['email'] ?? '').toString().trim().toLowerCase(),
      'phone': (p['phone'] ?? '').toString().trim(),
      'job_title': (p['job_title'] ?? '').toString().trim(),
      'requested_department_id': dept?.id,
      'requested_department_name': dept?.name,
      'note': (p['note'] ?? '').toString().trim(),
      'status': 'pending',
      'reviewer_name': null,
      'review_note': '',
      'created_at': DateTime.now().toIso8601String(),
    };
    _registrationRequests = [raw, ..._registrationRequests];
    _notifications = [
      {
        'id': _nextNotifId++,
        'title': 'طلب تسجيل حساب جديد بانتظار موافقتك',
        'body': '${raw['full_name']} (${raw['email']})',
        'kind': 'info',
        'reference_id': raw['id'],
        'is_read': false,
        'created_at': DateTime.now().toIso8601String(),
      },
      ..._notifications,
    ];
    return 'تم إرسال طلب تسجيل الحساب بنجاح وهو الآن بانتظار موافقة مدير النظام.';
  }

  List<RegistrationRequest> getRegistrationRequests() =>
      _registrationRequests.map(RegistrationRequest.fromJson).toList();

  String reviewRegistrationRequest(
    int id, {
    required String decision,
    String role = 'agent',
    int? departmentId,
    int? shiftId,
    Map<String, bool>? permissions,
    String reviewNote = '',
  }) {
    final idx = _registrationRequests.indexWhere((r) => r['id'] == id);
    if (idx < 0) return 'الطلب غير موجود';
    final copy = Map<String, dynamic>.from(_registrationRequests[idx]);
    copy['status'] = decision == 'approve' ? 'approved' : 'rejected';
    copy['reviewer_name'] = currentUser?.fullName ?? 'مدير النظام';
    copy['review_note'] = reviewNote;
    _registrationRequests[idx] = copy;

    if (decision == 'approve') {
      final deptId = departmentId ?? (copy['requested_department_id'] as int?);
      final dept = _departments.where((d) => d.id == deptId).firstOrNull;
      final shift = _shifts.where((s) => s.id == (shiftId ?? 1)).firstOrNull;
      final empId = _nextEmpId++;
      final ds = dept?.settings ?? const DepartmentSettings();
      final merged = _mergeDeptPermissions(_defaultsForRole(role), ds);
      if (permissions != null) merged.addAll(permissions);
      _employees = [
        ..._employees,
        Employee(
          id: empId,
          employeeCode: 'MSR-${100 + empId}',
          fullName: copy['full_name'] as String,
          email: copy['email'] as String,
          phone: (copy['phone'] ?? '') as String,
          role: role,
          jobTitle: (copy['job_title'] ?? 'موظف') as String,
          departmentId: dept?.id,
          departmentName: dept?.name,
          shiftId: shift?.id,
          shiftName: shift?.name,
          shiftStartTime: shift?.startTime,
          shiftEndTime: shift?.endTime,
          status: 'active',
          avatarColor: '#0369A1',
          currentLat: _zone.lat + 0.002,
          currentLng: _zone.lng + 0.002,
          permissions: merged,
          departmentHomeScreen: ds.homeScreen,
          departmentSettings: ds,
        ),
      ];
      return 'تمت الموافقة على الطلب وإنشاء حساب الموظف بنجاح';
    }
    return 'تم رفض طلب التسجيل';
  }

  GeofenceZone getGeofence() => _zone;

  GeofenceZone saveGeofence({
    required String name,
    required String address,
    required double lat,
    required double lng,
    required int radiusMeters,
  }) {
    _zone = GeofenceZone(
      id: _zone.id,
      name: name,
      address: address,
      lat: lat,
      lng: lng,
      radiusMeters: radiusMeters,
    );
    return _zone;
  }

  List<PermissionDefinition> getPermissionDefs() => _permDefs;

  UiSettings getUiSettings() => UiSettings(Map<String, bool>.from(_uiSettings));

  UiSettings saveUiSettings(Map<String, bool> next) {
    _uiSettings = Map<String, bool>.from(UiSettings.defaults)..addAll(next);
    return UiSettings(Map<String, bool>.from(_uiSettings));
  }

  Employee updatePermissions(int employeeId, Map<String, bool> permissions) {
    final idx = _employees.indexWhere((e) => e.id == employeeId);
    final updated = _employees[idx].copyWith(permissions: {..._employees[idx].permissions, ...permissions});
    _employees[idx] = updated;
    if (currentUser?.id == employeeId) currentUser = updated;
    return updated;
  }

  void updateEmployeeLocation(int employeeId, double lat, double lng) {
    final idx = _employees.indexWhere((e) => e.id == employeeId);
    if (idx < 0) return;
    _employees[idx] = _employees[idx].copyWith(currentLat: lat, currentLng: lng);
  }

  DashboardData getDashboard() {
    final open = _tickets.where((t) => t['status'] == 'open').length;
    final inProg = _tickets.where((t) => t['status'] == 'in_progress').length;
    final waiting = _tickets.where((t) => t['status'] == 'waiting').length;
    final resolved = _tickets.where((t) => t['status'] == 'resolved' || t['status'] == 'closed').length;
    final criticalOpen = _tickets
        .where((t) => t['priority'] == 'critical' && t['status'] != 'resolved' && t['status'] != 'closed')
        .length;
    final unassigned = _tickets
        .where((t) => t['assignee_id'] == null && t['status'] != 'resolved' && t['status'] != 'closed')
        .length;
    final present = _attendance.where((a) => a['status'] == 'present' || a['status'] == 'late').length;
    final late = _attendance.where((a) => a['status'] == 'late').length;
    final pendingLeaves = _leaves.where((l) => l['status'] == 'pending').length;
    final unread = _notifications.where((n) => n['is_read'] == false).length;

    final workload = _employees.where((e) => e.role != 'admin').map((e) {
      final active = _tickets
          .where((t) => t['assignee_id'] == e.id && t['status'] != 'resolved' && t['status'] != 'closed')
          .length;
      final done = _tickets
          .where((t) => t['assignee_id'] == e.id && (t['status'] == 'resolved' || t['status'] == 'closed'))
          .length;
      return TeamWorkloadItem(
        id: e.id,
        fullName: e.fullName,
        jobTitle: e.jobTitle,
        avatarColor: e.avatarColor,
        activeTickets: active,
        resolvedTickets: done,
      );
    }).toList();

    return DashboardData(
      totalEmployees: _employees.length,
      presentToday: present,
      lateToday: late,
      pendingLeaves: pendingLeaves,
      totalTickets: _tickets.length,
      openCount: open,
      inProgressCount: inProg,
      waitingCount: waiting,
      resolvedCount: resolved,
      criticalOpen: criticalOpen,
      unassignedCount: unassigned,
      slaComplianceRate: 92,
      avgResponseMinutes: 18,
      avgResolveMinutes: 115,
      unreadNotifications: unread,
      teamWorkload: workload,
      urgentTickets: _tickets.where((t) => t['status'] != 'resolved' && t['status'] != 'closed').take(4).toList(),
    );
  }

  LivePresenceData getLivePresence() {
    final now = DateTime.now();
    final onTask = <LiveTaskMember>[];
    final returning = <LiveReturningMember>[];
    final onTaskIds = <int>{};
    final returningIds = <int>{};

    for (final t in _tickets) {
      final assigneeId = t['assignee_id'] as int?;
      if (assigneeId == null) continue;
      final fs = (t['field_status'] as String?) ?? '';
      final emp = _employees.where((e) => e.id == assigneeId).firstOrNull;
      if (emp == null || emp.status == 'inactive') continue;

      if (fs == 'started_trip' || fs == 'arrived' || fs == 'work_started') {
        if (onTaskIds.add(assigneeId)) {
          onTask.add(LiveTaskMember(
            employeeId: emp.id,
            fullName: emp.fullName,
            jobTitle: emp.jobTitle,
            departmentName: emp.departmentName ?? '',
            avatarColor: emp.avatarColor,
            ticketId: (t['id'] as num).toInt(),
            ticketNumber: (t['ticket_number'] as String?) ?? '',
            title: (t['title'] as String?) ?? '',
            clientName: (t['requester_name'] as String?) ?? '',
            clientAddress: (t['client_address'] as String?) ?? '',
            fieldStatus: fs,
            priority: (t['priority'] as String?) ?? 'medium',
            startedTripAt: t['started_trip_at'] as String?,
            arrivedAt: t['arrived_at'] as String?,
            workStartedAt: t['work_started_at'] as String?,
            elapsedMinutes: 25,
          ));
        }
      } else if ((fs == 'returning_to_company' || fs == 'departed') &&
          t['returned_to_company_at'] == null &&
          !onTaskIds.contains(assigneeId) &&
          returningIds.add(assigneeId)) {
        double? distKm;
        int? etaMin = (t['return_eta_minutes'] as num?)?.toInt();
        String source = etaMin != null && etaMin > 0 ? 'manual' : 'unknown';
        if (emp.currentLat != null && emp.currentLng != null) {
          final meters = haversineMeters(emp.currentLat!, emp.currentLng!, _zone.lat, _zone.lng);
          distKm = (meters / 100.0).round() / 10.0;
          if (source == 'unknown') {
            etaMin = ((distKm / 35.0) * 60.0).round().clamp(1, 600);
            source = 'gps';
          }
        }
        returning.add(LiveReturningMember(
          employeeId: emp.id,
          fullName: emp.fullName,
          jobTitle: emp.jobTitle,
          departmentName: emp.departmentName ?? '',
          avatarColor: emp.avatarColor,
          ticketId: (t['id'] as num).toInt(),
          ticketNumber: (t['ticket_number'] as String?) ?? '',
          title: (t['title'] as String?) ?? '',
          clientName: (t['requester_name'] as String?) ?? '',
          fieldStatus: fs,
          departedAt: t['departed_at'] as String?,
          returningStartedAt: t['returning_started_at'] as String?,
          distanceKm: distKm,
          etaMinutes: etaMin,
          etaSource: source,
          lastLocationAt: null,
          currentLat: emp.currentLat,
          currentLng: emp.currentLng,
        ));
      }
    }

    final inOffice = <LiveOfficeMember>[];
    final today = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    for (final a in _attendance) {
      if (a['work_date'] != today || a['check_out_at'] != null) continue;
      final empId = (a['employee_id'] as num?)?.toInt();
      if (empId == null || onTaskIds.contains(empId) || returningIds.contains(empId)) continue;
      final emp = _employees.where((e) => e.id == empId).firstOrNull;
      if (emp == null) continue;
      inOffice.add(LiveOfficeMember(
        employeeId: emp.id,
        fullName: emp.fullName,
        jobTitle: emp.jobTitle,
        departmentName: emp.departmentName ?? '',
        avatarColor: emp.avatarColor,
        checkInAt: a['check_in_at'] as String?,
        status: (a['status'] as String?) ?? 'present',
        withinZone: a['within_zone'] == true || a['within_zone'] == 1,
        approvalStatus: (a['approval_status'] as String?) ?? 'approved',
        zoneName: (a['zone_name'] as String?) ?? '',
        distanceMeters: (a['distance_meters'] as num?)?.toInt(),
      ));
    }

    returning.sort((a, b) => (a.etaMinutes ?? 9999).compareTo(b.etaMinutes ?? 9999));
    final nearestEta = returning.where((r) => r.etaMinutes != null).map((r) => r.etaMinutes).firstOrNull;
    return LivePresenceData(
      inOfficeCount: inOffice.length,
      onTaskCount: onTask.length,
      returningCount: returning.length,
      nearestEtaMinutes: nearestEta,
      avgSpeedKmh: 35,
      hasGeofence: true,
      geofenceName: _zone.name,
      inOffice: inOffice,
      onTask: onTask,
      returning: returning,
    );
  }

  List<Department> getDepartments() => _departments;
  List<Shift> getShifts() => _shifts;

  Department createDepartment({required String name, required String description, int? managerId}) {
    final mgr = _employees.where((e) => e.id == managerId).firstOrNull;
    final d = Department(
      id: _nextDeptId++,
      name: name,
      description: description,
      managerId: mgr?.id,
      managerName: mgr?.fullName,
    );
    _departments = [..._departments, d];
    return d;
  }

  Department updateDepartmentManager(int deptId, int? managerId) {
    final mgr = _employees.where((e) => e.id == managerId).firstOrNull;
    final idx = _departments.indexWhere((d) => d.id == deptId);
    final old = _departments[idx];
    final updated = Department(
      id: old.id,
      name: old.name,
      description: old.description,
      managerId: mgr?.id,
      managerName: mgr?.fullName,
      employeeCount: old.employeeCount,
      openTickets: old.openTickets,
      incomingRequests: old.incomingRequests,
      settings: old.settings,
    );
    _departments = List<Department>.from(_departments)..[idx] = updated;
    return updated;
  }

  Department saveDepartmentSettings(int deptId, DepartmentSettings settings) {
    final idx = _departments.indexWhere((d) => d.id == deptId);
    final old = _departments[idx];
    final updated = Department(
      id: old.id,
      name: old.name,
      description: old.description,
      managerId: old.managerId,
      managerName: old.managerName,
      employeeCount: old.employeeCount,
      openTickets: old.openTickets,
      incomingRequests: old.incomingRequests,
      settings: settings,
    );
    _departments = List<Department>.from(_departments)..[idx] = updated;
    _employees = _employees.map((e) {
      if (e.departmentId != deptId) return e;
      final mergedPerms = _mergeDeptPermissions(_defaultsForRole(e.role), settings);
      final nextEmp = e.copyWith(
        permissions: mergedPerms,
        departmentHomeScreen: settings.homeScreen,
        departmentSettings: settings,
      );
      if (currentUser?.id == e.id) currentUser = nextEmp;
      return nextEmp;
    }).toList();
    return updated;
  }

  List<Employee> getEmployees({int? departmentId, String? search}) {
    return _employees.where((e) {
      if (departmentId != null && e.departmentId != departmentId) return false;
      if (search != null && search.trim().isNotEmpty) {
        final s = search.trim();
        if (!e.fullName.contains(s) && !e.email.contains(s) && !e.jobTitle.contains(s)) return false;
      }
      return true;
    }).toList();
  }

  Employee createEmployee(Map<String, dynamic> p) {
    final id = _nextEmpId++;
    final dept = _departments.where((d) => d.id == p['department_id']).firstOrNull;
    final shift = _shifts.where((s) => s.id == p['shift_id']).firstOrNull;
    final role = (p['role'] ?? 'agent') as String;
    final deptSettings = dept?.settings ?? const DepartmentSettings();
    final emp = Employee(
      id: id,
      employeeCode: 'MSR-${100 + id}',
      fullName: (p['full_name'] ?? '') as String,
      email: (p['email'] ?? '') as String,
      phone: (p['phone'] ?? '') as String,
      role: role,
      jobTitle: (p['job_title'] ?? 'فني دعم فني') as String,
      departmentId: dept?.id,
      departmentName: dept?.name,
      shiftId: shift?.id,
      shiftName: shift?.name,
      shiftStartTime: shift?.startTime,
      shiftEndTime: shift?.endTime,
      status: 'active',
      avatarColor: '#0284C7',
      currentLat: _zone.lat + 0.004,
      currentLng: _zone.lng + 0.004,
      permissions: _mergeDeptPermissions(_defaultsForRole(role), deptSettings),
      departmentHomeScreen: deptSettings.homeScreen,
      departmentSettings: deptSettings,
    );
    _employees = [..._employees, emp];
    return emp;
  }

  Employee updateEmployee(int id, Map<String, dynamic> p) {
    final idx = _employees.indexWhere((e) => e.id == id);
    final old = _employees[idx];
    final dept = p.containsKey('department_id')
        ? _departments.where((d) => d.id == p['department_id']).firstOrNull
        : _departments.where((d) => d.id == old.departmentId).firstOrNull;
    final shift = p.containsKey('shift_id')
        ? _shifts.where((s) => s.id == p['shift_id']).firstOrNull
        : null;
    final nextRole = (p['role'] ?? old.role) as String;
    final deptSettings = dept?.settings ?? const DepartmentSettings();
    final updated = Employee(
      id: old.id,
      employeeCode: old.employeeCode,
      fullName: (p['full_name'] ?? old.fullName) as String,
      email: (p['email'] ?? old.email) as String,
      phone: (p['phone'] ?? old.phone) as String,
      role: nextRole,
      jobTitle: (p['job_title'] ?? old.jobTitle) as String,
      departmentId: p.containsKey('department_id') ? dept?.id : old.departmentId,
      departmentName: p.containsKey('department_id') ? dept?.name : old.departmentName,
      shiftId: p.containsKey('shift_id') ? shift?.id : old.shiftId,
      shiftName: p.containsKey('shift_id') ? shift?.name : old.shiftName,
      shiftStartTime: p.containsKey('shift_id') ? shift?.startTime : old.shiftStartTime,
      shiftEndTime: p.containsKey('shift_id') ? shift?.endTime : old.shiftEndTime,
      status: (p['status'] ?? old.status) as String,
      avatarColor: old.avatarColor,
      activeTickets: old.activeTickets,
      currentLat: old.currentLat,
      currentLng: old.currentLng,
      permissions: p.containsKey('department_id')
          ? _mergeDeptPermissions(_defaultsForRole(nextRole), deptSettings)
          : old.permissions,
      departmentHomeScreen: deptSettings.homeScreen,
      departmentSettings: deptSettings,
    );
    _employees[idx] = updated;
    if (currentUser?.id == id) currentUser = updated;
    return updated;
  }

  List<Ticket> getTickets({String? status, String? search, bool mine = false}) {
    final u = currentUser;
    return _tickets.where((t) {
      if (u != null && (mine || (u.role == 'agent' && !u.can('manage_tasks')))) {
        final assistants = (t['assistant_ids'] as List<dynamic>? ?? []);
        final isMine = t['assignee_id'] == u.id || assistants.contains(u.id);
        if (!isMine) return false;
      }
      if (status != null && status.isNotEmpty && t['status'] != status) return false;
      if (search != null && search.trim().isNotEmpty) {
        final s = search.trim().toLowerCase();
        final hit = (t['title'] as String).toLowerCase().contains(s) ||
            (t['ticket_number'] as String).toLowerCase().contains(s) ||
            (t['requester_name'] as String).toLowerCase().contains(s);
        if (!hit) return false;
      }
      return true;
    }).map(_hydrateTicket).toList();
  }

  (Ticket, List<TicketNote>, List<TaskReport>, List<TaskRejection>, List<TaskSubtask>) getTicketDetail(int id) {
    final raw = _tickets.firstWhere((t) => t['id'] == id);
    final notes = _notes.where((n) => n['ticket_id'] == id).map(TicketNote.fromJson).toList();
    final reports = _reports.where((r) => r['ticket_id'] == id).map(TaskReport.fromJson).toList();
    final rejs = _rejections.where((r) => r['ticket_id'] == id).map(TaskRejection.fromJson).toList();
    final subs = _subtasks.where((s) => s['ticket_id'] == id).map(TaskSubtask.fromJson).toList();
    return (_hydrateTicket(raw), notes, reports, rejs, subs);
  }

  Ticket createTicket(Map<String, dynamic> p) {
    final id = _nextTicketId++;
    final assignee = _employees.where((e) => e.id == p['assignee_id']).firstOrNull;
    final sup = _employees.where((e) => e.id == (p['supervisor_id'] ?? currentUser?.id)).firstOrNull;
    final assistants = (p['assistant_ids'] as List<dynamic>? ?? [])
        .map((e) => e as int)
        .where((aid) => aid != assignee?.id)
        .toSet()
        .toList();
    final now = DateTime.now();
    final raw = <String, dynamic>{
      'id': id,
      'ticket_number': 'TK-${2040 + id}',
      'title': (p['title'] ?? '') as String,
      'description': (p['description'] ?? '') as String,
      'category': (p['category'] ?? 'دعم تقني') as String,
      'priority': (p['priority'] ?? 'medium') as String,
      'status': 'open',
      'field_status': 'assigned',
      'requester_name': (p['requester_name'] ?? '') as String,
      'requester_contact': (p['requester_contact'] ?? '') as String,
      'client_address': (p['client_address'] ?? '') as String,
      'client_lat': p.containsKey('client_lat') ? p['client_lat'] : null,
      'client_lng': p.containsKey('client_lng') ? p['client_lng'] : null,
      'department_id': currentUser?.departmentId ?? 1,
      'department_name': currentUser?.departmentName ?? 'الدعم الفني والصيانة',
      'supervisor_id': sup?.id,
      'supervisor_name': sup?.fullName,
      'assignee_id': assignee?.id,
      'assignee_name': assignee?.fullName,
      'assignee_color': assignee?.avatarColor,
      'assistant_ids': assistants,
      'rejection_reason': '',
      'transfer_history': <Map<String, dynamic>>[],
      'sla_state': 'on_track',
      'sla_response_due_at': now.add(const Duration(minutes: 60)).toIso8601String(),
      'sla_resolve_due_at': now.add(const Duration(minutes: 240)).toIso8601String(),
      'resolve_minutes_remaining': 240,
      'notes_count': 0,
      'reports_count': 0,
      'created_at': now.toIso8601String(),
    };
    _tickets = [raw, ..._tickets];
    if (p['subtasks'] is List) {
      for (final st in (p['subtasks'] as List)) {
        if (st is Map) {
          final title = (st['title'] ?? '').toString().trim();
          if (title.isEmpty) continue;
          final items = (st['items'] as List<dynamic>? ?? [])
              .map((e) => e.toString().trim())
              .where((s) => s.isNotEmpty)
              .toList();
          createSubtask(id, title: title, assigneeId: st['assignee_id'] as int?, items: items);
        }
      }
    }
    return _hydrateTicket(raw);
  }

  Ticket updateTicket(int id, Map<String, dynamic> p) {
    final idx = _tickets.indexWhere((t) => t['id'] == id);
    final updated = Map<String, dynamic>.from(_tickets[idx]);
    for (final k in ['title', 'description', 'category', 'priority', 'status', 'requester_name', 'requester_contact', 'client_address']) {
      if (p.containsKey(k)) updated[k] = p[k];
    }
    if (p.containsKey('assignee_id')) {
      final assignee = _employees.where((e) => e.id == p['assignee_id']).firstOrNull;
      updated['assignee_id'] = assignee?.id;
      updated['assignee_name'] = assignee?.fullName;
      updated['assignee_color'] = assignee?.avatarColor;
    }
    if (p.containsKey('assistant_ids') && p['assistant_ids'] is List) {
      final primaryId = updated['assignee_id'];
      updated['assistant_ids'] = (p['assistant_ids'] as List<dynamic>)
          .map((e) => e as int)
          .where((aid) => aid != primaryId)
          .toSet()
          .toList();
    }
    _tickets[idx] = updated;
    return _hydrateTicket(updated);
  }

  TaskSubtask createSubtask(int ticketId, {required String title, int? assigneeId, List<String> items = const []}) {
    final id = _nextSubtaskId++;
    final emp = _employees.where((e) => e.id == assigneeId).firstOrNull;
    final checklist = <Map<String, dynamic>>[];
    for (var i = 0; i < items.length; i++) {
      final txt = items[i].trim();
      if (txt.isEmpty) continue;
      checklist.add({'id': i + 1, 'text': txt, 'done': false, 'done_at': null});
    }
    final raw = <String, dynamic>{
      'id': id,
      'ticket_id': ticketId,
      'assignee_id': emp?.id,
      'assignee_name': emp?.fullName ?? 'غير محدد',
      'assignee_color': emp?.avatarColor ?? '#0F766E',
      'title': title,
      'items': checklist,
    };
    _subtasks = [..._subtasks, raw];
    return TaskSubtask.fromJson(raw);
  }

  TaskSubtask updateSubtask(
    int ticketId,
    int subtaskId, {
    int? toggleItemId,
    bool? done,
    bool? selectAll,
    String? addItem,
    String? title,
    int? assigneeId,
  }) {
    final idx = _subtasks.indexWhere((s) => s['id'] == subtaskId && s['ticket_id'] == ticketId);
    final raw = Map<String, dynamic>.from(_subtasks[idx]);
    final items = (raw['items'] as List<dynamic>)
        .map((e) => Map<String, dynamic>.from(e as Map<String, dynamic>))
        .toList();
    final now = DateTime.now().toIso8601String();

    if (title != null && title.trim().isNotEmpty) raw['title'] = title.trim();
    if (assigneeId != null) {
      final emp = _employees.where((e) => e.id == assigneeId).firstOrNull;
      raw['assignee_id'] = emp?.id;
      raw['assignee_name'] = emp?.fullName ?? 'غير محدد';
      raw['assignee_color'] = emp?.avatarColor ?? '#0F766E';
    }
    if (addItem != null && addItem.trim().isNotEmpty) {
      final nextId = items.fold<int>(0, (m, it) => (it['id'] as int) > m ? (it['id'] as int) : m) + 1;
      items.add({'id': nextId, 'text': addItem.trim(), 'done': false, 'done_at': null});
    }
    if (toggleItemId != null) {
      for (final it in items) {
        if (it['id'] == toggleItemId) {
          final next = done ?? !(it['done'] == true);
          it['done'] = next;
          it['done_at'] = next ? now : null;
        }
      }
    }
    if (selectAll != null) {
      for (final it in items) {
        it['done'] = selectAll;
        it['done_at'] = selectAll ? (it['done_at'] ?? now) : null;
      }
    }
    raw['items'] = items;
    _subtasks[idx] = raw;
    return TaskSubtask.fromJson(raw);
  }

  void deleteSubtask(int ticketId, int subtaskId) {
    _subtasks = _subtasks.where((s) => !(s['id'] == subtaskId && s['ticket_id'] == ticketId)).toList();
  }

  List<TaskLocationLog> getTaskLocationLogs(int ticketId) {
    return _locationLogs
        .where((l) => l['ticket_id'] == ticketId)
        .map(TaskLocationLog.fromJson)
        .toList();
  }

  Ticket updateFieldStatus(
    int id,
    String fieldStatus, {
    String rejectionReason = '',
    double? lat,
    double? lng,
    double? accuracyMeters,
    int? returnEtaMinutes,
  }) {
    final idx = _tickets.indexWhere((t) => t['id'] == id);
    final u = Map<String, dynamic>.from(_tickets[idx]);
    u['field_status'] = fieldStatus;
    if (fieldStatus == 'rejected') {
      u['rejection_reason'] = rejectionReason;
      u['status'] = 'open';
      u['assignee_id'] = null;
      u['assignee_name'] = null;
      _rejections = [
        {
          'id': _nextRejId++,
          'ticket_id': id,
          'ticket_number': u['ticket_number'],
          'ticket_title': u['title'],
          'employee_id': currentUser?.id ?? 3,
          'employee_name': currentUser?.fullName ?? 'فني',
          'reason': rejectionReason,
          'created_at': DateTime.now().toIso8601String(),
        },
        ..._rejections,
      ];
      _notifications = [
        {
          'id': _nextNotifId++,
          'title': 'تم رفض المهمة ${u['ticket_number']}',
          'body': 'السبب: $rejectionReason',
          'kind': 'evaluation',
          'reference_id': id,
          'is_read': false,
          'created_at': DateTime.now().toIso8601String(),
        },
        ..._notifications,
      ];
    } else if (fieldStatus == 'accepted' || fieldStatus == 'started_trip' || fieldStatus == 'work_started') {
      u['status'] = 'in_progress';
      if (u['assignee_id'] == null && currentUser != null) {
        u['assignee_id'] = currentUser!.id;
        u['assignee_name'] = currentUser!.fullName;
        u['assignee_color'] = currentUser!.avatarColor;
      }
    } else if (fieldStatus == 'paused_later') {
      u['status'] = 'waiting';
    } else if (fieldStatus == 'completed' || fieldStatus == 'departed') {
      u['status'] = 'resolved';
    } else if (fieldStatus == 'returning_to_company') {
      u['returning_started_at'] = DateTime.now().toIso8601String();
      if (returnEtaMinutes != null && returnEtaMinutes > 0) {
        u['return_eta_minutes'] = returnEtaMinutes;
      }
    } else if (fieldStatus == 'returned_to_company') {
      u['returned_to_company_at'] = DateTime.now().toIso8601String();
      u['return_eta_minutes'] = 0;
    }
    _tickets[idx] = u;

    const checkpoints = {
      'started_trip',
      'arrived',
      'work_started',
      'paused_later',
      'completed',
      'departed',
      'returning_to_company',
      'returned_to_company',
    };
    if (checkpoints.contains(fieldStatus)) {
      final emp = currentUser ?? _employees.first;
      final pLat = lat ?? emp.currentLat ?? _zone.lat;
      final pLng = lng ?? emp.currentLng ?? _zone.lng;
      final cLat = (u['client_lat'] as num?)?.toDouble();
      final cLng = (u['client_lng'] as num?)?.toDouble();
      final dist = (cLat != null && cLng != null) ? haversineMeters(pLat, pLng, cLat, cLng) : null;
      _locationLogs = [
        ..._locationLogs,
        {
          'id': _nextLogId++,
          'ticket_id': id,
          'employee_id': emp.id,
          'employee_name': emp.fullName,
          'employee_color': emp.avatarColor,
          'event_type': fieldStatus,
          'lat': pLat,
          'lng': pLng,
          'accuracy_meters': accuracyMeters ?? 10.0,
          'distance_to_client_meters': dist,
          'recorded_at': DateTime.now().toIso8601String(),
        },
      ];
      updateEmployeeLocation(emp.id, pLat, pLng);
    }

    return _hydrateTicket(u);
  }

  Ticket transferTicket(int id, int toEmployeeId, String reason) {
    final idx = _tickets.indexWhere((t) => t['id'] == id);
    final u = Map<String, dynamic>.from(_tickets[idx]);
    final target = _employees.firstWhere((e) => e.id == toEmployeeId);
    final history = List<Map<String, dynamic>>.from(u['transfer_history'] as List<dynamic>? ?? []);
    history.add({
      'from': u['assignee_name'] ?? 'غير مسندة',
      'to': target.fullName,
      'by': currentUser?.fullName ?? 'المشرف',
      'reason': reason,
      'at': DateTime.now().toIso8601String(),
    });
    u['transfer_history'] = history;
    u['assignee_id'] = target.id;
    u['assignee_name'] = target.fullName;
    u['assignee_color'] = target.avatarColor;
    u['field_status'] = 'assigned';
    _tickets[idx] = u;
    return _hydrateTicket(u);
  }

  Ticket updateAssistants(int id, List<int> assistantIds) {
    final idx = _tickets.indexWhere((t) => t['id'] == id);
    final u = Map<String, dynamic>.from(_tickets[idx]);
    u['assistant_ids'] = assistantIds.where((aid) => aid != u['assignee_id']).toSet().toList();
    _tickets[idx] = u;
    return _hydrateTicket(u);
  }

  TaskReport addReport(int ticketId, Map<String, dynamic> p) {
    final u = currentUser ?? _employees.first;
    final raw = <String, dynamic>{
      'id': _nextReportId++,
      'ticket_id': ticketId,
      'author_id': u.id,
      'author_name': u.fullName,
      'author_color': u.avatarColor,
      'report_stage': (p['report_stage'] == 'in_progress') ? 'in_progress' : 'final',
      'summary': (p['summary'] ?? '') as String,
      'parts_used': (p['parts_used'] ?? '') as String,
      'recommendations': (p['recommendations'] ?? '') as String,
      'duration_minutes': (p['duration_minutes'] ?? 0) as int,
      'client_status': (p['client_status'] ?? 'مكتمل') as String,
      'created_at': DateTime.now().toIso8601String(),
    };
    _reports = [raw, ..._reports];
    return TaskReport.fromJson(raw);
  }

  TicketNote addTicketNote(int ticketId, String content, bool isInternal) {
    final u = currentUser ?? _employees.first;
    final raw = <String, dynamic>{
      'id': _nextNoteId++,
      'ticket_id': ticketId,
      'content': content,
      'is_internal': isInternal,
      'author_name': u.fullName,
      'author_role': u.role,
      'author_color': u.avatarColor,
      'created_at': DateTime.now().toIso8601String(),
    };
    _notes = [..._notes, raw];
    return TicketNote.fromJson(raw);
  }

  Map<String, dynamic> getMapOverview() {
    final alerts = <NearbyAlert>[];
    for (final t in _tickets) {
      if (t['assignee_id'] != null || t['status'] == 'resolved' || t['status'] == 'closed') continue;
      final tLat = (t['client_lat'] as num?)?.toDouble();
      final tLng = (t['client_lng'] as num?)?.toDouble();
      if (tLat == null || tLng == null) continue;
      for (final e in _employees) {
        if (e.role == 'client' || e.currentLat == null || e.currentLng == null) continue;
        final d = haversineKm(e.currentLat!, e.currentLng!, tLat, tLng);
        if (d <= 3.0) {
          final isOnLeave = e.status == 'on_leave';
          final busyCount = _tickets
              .where((tk) => tk['assignee_id'] == e.id && tk['status'] != 'resolved' && tk['status'] != 'closed')
              .length;
          alerts.add(NearbyAlert(
            ticketId: t['id'] as int,
            ticketNumber: t['ticket_number'] as String,
            ticketTitle: t['title'] as String,
            technicianId: e.id,
            technicianName: e.fullName,
            availabilityStatus: isOnLeave ? 'on_leave' : (busyCount > 0 ? 'busy' : 'available'),
            availabilityLabel: isOnLeave ? 'في إجازة' : (busyCount > 0 ? 'في مهمة' : 'متاح'),
            distanceKm: d,
            priority: t['priority'] as String,
          ));
        }
      }
    }
    alerts.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return {
      'zone': _zone,
      'technicians': _employees.where((e) => e.currentLat != null && e.currentLng != null).toList(),
      'tasks': _tickets.map(_hydrateTicket).toList(),
      'nearbyAlerts': alerts,
    };
  }

  List<TechnicianEvaluation> getEvaluations() {
    return _employees.where((e) => e.role != 'admin').map((e) {
      final completed = _tickets
          .where((t) => t['assignee_id'] == e.id && (t['status'] == 'resolved' || t['status'] == 'closed'))
          .length;
      final active = _tickets
          .where((t) => t['assignee_id'] == e.id && t['status'] != 'resolved' && t['status'] != 'closed')
          .length;
      final rejs = _rejections.where((r) => r['employee_id'] == e.id).map(TaskRejection.fromJson).toList();
      final reps = _reports.where((r) => r['author_id'] == e.id).length;
      final total = completed + active + rejs.length;
      final score = total == 0 ? 85 : (((completed * 1.2 + active * 0.7 + reps * 0.5) / (total + 0.5)) * 100 - rejs.length * 10).round().clamp(0, 100);
      return TechnicianEvaluation(
        id: e.id,
        fullName: e.fullName,
        jobTitle: e.jobTitle,
        avatarColor: e.avatarColor,
        departmentName: e.departmentName ?? '',
        completedCount: completed,
        activeCount: active,
        rejectionCount: rejs.length,
        reportCount: reps,
        score: score,
        rejections: rejs,
      );
    }).toList();
  }

  final List<Map<String, dynamic>> _taskVisits = [];
  final List<Map<String, dynamic>> _pointPenalties = [];

  Map<String, dynamic> getTicketVisits(int ticketId) {
    final visits = _taskVisits.where((v) => v['ticket_id'] == ticketId).toList();
    final total = visits.fold<int>(0, (s, v) => s + ((v['duration_minutes'] as int?) ?? 0));
    return {'visits': visits, 'total_minutes': total};
  }

  Map<String, dynamic> recordTicketVisit(
    int ticketId, {
    required String action,
    int durationMinutes = 0,
    String postponeReason = '',
    String nextVisitAt = '',
  }) {
    final u = currentUser ?? _employees.first;
    final now = DateTime.now().toIso8601String();
    final existing = _taskVisits.where((v) => v['ticket_id'] == ticketId).toList();
    final nextNum = existing.isEmpty ? 1 : (existing.last['visit_number'] as int) + 1;
    final tIdx = _tickets.indexWhere((t) => t['id'] == ticketId);

    if (action == 'start_visit') {
      final visit = <String, dynamic>{
        'id': _taskVisits.length + 1,
        'ticket_id': ticketId,
        'employee_id': u.id,
        'employee_name': u.fullName,
        'visit_number': nextNum,
        'work_started_at': now,
        'duration_minutes': 0,
        'outcome': 'active',
        'postpone_reason': '',
        'next_visit_at': '',
        'created_at': now,
      };
      _taskVisits.add(visit);
      if (tIdx >= 0) {
        _tickets[tIdx] = {..._tickets[tIdx], 'status': 'in_progress', 'field_status': 'work_started'};
      }
      return {'visit': visit, 'message': 'تم بدء الزيارة رقم #$nextNum'};
    }

    final isFinal = action == 'complete_final';
    final outcome = isFinal ? 'completed' : 'continue_later';
    Map<String, dynamic> saved;
    if (existing.isNotEmpty && existing.last['outcome'] == 'active') {
      final activeIdx = _taskVisits.lastIndexWhere((v) => v['ticket_id'] == ticketId && v['outcome'] == 'active');
      saved = {
        ..._taskVisits[activeIdx],
        'completed_at': now,
        'duration_minutes': durationMinutes > 0 ? durationMinutes : 25,
        'outcome': outcome,
        'postpone_reason': postponeReason,
        'next_visit_at': nextVisitAt,
      };
      _taskVisits[activeIdx] = saved;
    } else {
      saved = {
        'id': _taskVisits.length + 1,
        'ticket_id': ticketId,
        'employee_id': u.id,
        'employee_name': u.fullName,
        'visit_number': nextNum,
        'work_started_at': now,
        'completed_at': now,
        'duration_minutes': durationMinutes > 0 ? durationMinutes : 30,
        'outcome': outcome,
        'postpone_reason': postponeReason,
        'next_visit_at': nextVisitAt,
        'created_at': now,
      };
      _taskVisits.add(saved);
    }

    if (tIdx >= 0) {
      _tickets[tIdx] = {
        ..._tickets[tIdx],
        'status': isFinal ? 'resolved' : 'waiting',
        'field_status': isFinal ? 'completed' : 'departed',
      };
    }
    return {
      'visit': saved,
      'message': isFinal ? 'تم إنهاء المهمة نهائياً وإغلاق الزيارة' : 'تم تسجيل الزيارة ووضع المهمة بانتظار الاستكمال',
    };
  }

  Map<String, dynamic> getPointsLeaderboard({String period = 'month', String? value}) {
    final u = currentUser;
    final isMgr = u == null || u.isManager || u.can('view_evaluations');
    final now = DateTime.now();
    final pv = value ?? (period == 'year' ? now.toIso8601String().substring(0, 4) : now.toIso8601String().substring(0, 7));

    final emps = _employees.where((e) => e.role != 'client' && (isMgr || e.id == u.id)).toList();
    final leaderboard = emps.map((emp) {
      final done = _tickets.where((t) => t['assignee_id'] == emp.id && (t['status'] == 'resolved' || t['status'] == 'closed')).length;
      final taskPts = done * 10;
      final respPts = done * 5;
      final timePts = done * 5;
      final reps = _reports.where((r) => r['author_id'] == emp.id).length;
      final repPts = reps * 3;
      final rejs = _rejections.where((r) => r['employee_id'] == emp.id).length;
      final rejPen = rejs * 3;
      final attPresent = _attendance.where((a) => a['employee_id'] == emp.id && a['status'] == 'present').length;
      final attLate = _attendance.where((a) => a['employee_id'] == emp.id && a['status'] == 'late').length;
      final attAbsent = _attendance.where((a) => a['employee_id'] == emp.id && a['status'] == 'absent').length;
      final attPts = attPresent * 3 - attLate * 2 - attAbsent * 5;

      final pens = _pointPenalties.where((p) => p['employee_id'] == emp.id).toList();
      final penPts = pens.fold<int>(0, (s, p) => s + ((p['points_deducted'] as int?) ?? 0));
      final grouped = <String, Map<String, dynamic>>{};
      for (final p in pens) {
        final code = p['reason_code'] as String;
        grouped.putIfAbsent(code, () => {'reason_code': code, 'reason_label': p['reason_label'], 'count': 0, 'total_deducted': 0});
        grouped[code]!['count'] = (grouped[code]!['count'] as int) + 1;
        grouped[code]!['total_deducted'] = (grouped[code]!['total_deducted'] as int) + ((p['points_deducted'] as int?) ?? 0);
      }

      return <String, dynamic>{
        'id': emp.id,
        'full_name': emp.fullName,
        'job_title': emp.jobTitle,
        'avatar_color': emp.avatarColor,
        'department_name': emp.departmentName ?? '',
        'completed_tasks': done,
        'avg_response_minutes': done > 0 ? 18 : 0,
        'task_points': taskPts,
        'response_points': respPts,
        'time_points': timePts,
        'report_points': repPts,
        'attendance_points': attPts,
        'present_days': attPresent,
        'late_days': attLate,
        'absent_days': attAbsent,
        'rejection_count': rejs,
        'rejection_penalty': rejPen,
        'manual_penalty_points': penPts,
        'grouped_penalties': grouped.values.toList(),
        'penalties': pens,
        'total_points': taskPts + respPts + timePts + repPts + attPts - rejPen - penPts,
      };
    }).toList();
    leaderboard.sort((a, b) => (b['total_points'] as int).compareTo(a['total_points'] as int));
    return {'period': period, 'period_value': pv, 'isManager': isMgr, 'leaderboard': leaderboard};
  }

  Map<String, dynamic> getPenaltyHistory(int employeeId, {String? reasonCode}) {
    final rows = _pointPenalties
        .where((p) => p['employee_id'] == employeeId && (reasonCode == null || reasonCode.isEmpty || p['reason_code'] == reasonCode))
        .toList();
    final nextRepeat = rows.length + 1;
    final suggested = nextRepeat == 1 ? 5 : nextRepeat == 2 ? 10 : 15;
    return {
      'employee_id': employeeId,
      'reason_code': reasonCode ?? '',
      'previous_count': rows.length,
      'next_repeat_number': nextRepeat,
      'suggested_deduction': suggested,
      'last_penalty': rows.isNotEmpty ? rows.first : null,
      'penalties': rows,
    };
  }

  Map<String, dynamic> issuePenalty({
    required int employeeId,
    required String reasonCode,
    required String reasonLabel,
    int? pointsDeducted,
    String note = '',
  }) {
    final prev = _pointPenalties.where((p) => p['employee_id'] == employeeId && p['reason_code'] == reasonCode).toList();
    final repeatCount = prev.length + 1;
    final deducted = pointsDeducted ?? (repeatCount == 1 ? 5 : repeatCount == 2 ? 10 : 15);
    final penalty = <String, dynamic>{
      'id': _pointPenalties.length + 1,
      'employee_id': employeeId,
      'reason_code': reasonCode,
      'reason_label': reasonLabel,
      'points_deducted': deducted,
      'repeat_count': repeatCount,
      'note': note,
      'parent_penalty_id': prev.isNotEmpty ? prev.first['id'] : null,
      'issued_by_name': currentUser?.fullName ?? 'مدير',
      'created_at': DateTime.now().toIso8601String(),
    };
    _pointPenalties.insert(0, penalty);
    return {
      'penalty': penalty,
      'message': repeatCount > 1
          ? 'تم خصم $deducted نقطة وربطها بالمخالفة السابقة (التكرار رقم $repeatCount)'
          : 'تم تسجيل خصم $deducted نقطة وإشعار الموظف',
    };
  }

  Map<String, dynamic> getAttendance() {
    final u = currentUser ?? _employees.first;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final myToday = _attendance.where((a) => a['employee_id'] == u.id && a['work_date'] == today).firstOrNull;
    final myHistory = _attendance.where((a) => a['employee_id'] == u.id).toList();
    final visibleRecords = u.can('view_all_attendance')
        ? _attendance.where((a) => a['work_date'] == today).toList()
        : myHistory;
    final outsidePending = u.can('approve_outside_attendance')
        ? _attendance.where((a) => a['approval_status'] == 'pending' && a['within_zone'] == false).toList()
        : <Map<String, dynamic>>[];
    return {
      'date': today,
      'zone': {
        'id': _zone.id,
        'name': _zone.name,
        'address': _zone.address,
        'lat': _zone.lat,
        'lng': _zone.lng,
        'radius_meters': _zone.radiusMeters,
      },
      'myToday': myToday,
      'myHistory': myHistory,
      'outsidePending': outsidePending,
      'summary': {
        'presentCount': _attendance.where((a) => a['work_date'] == today && a['status'] == 'present').length,
        'lateCount': _attendance.where((a) => a['work_date'] == today && a['status'] == 'late').length,
        'leaveCount': _attendance.where((a) => a['work_date'] == today && a['status'] == 'leave').length,
        'pendingOutsideCount': outsidePending.length,
      },
      'records': visibleRecords,
    };
  }

  List<AttendanceRecord> getEmployeeAttendance(int employeeId) {
    return _attendance
        .where((a) => a['employee_id'] == employeeId)
        .map(AttendanceRecord.fromJson)
        .toList();
  }

  String checkIn({double? lat, double? lng, String outsideReason = ''}) {
    final u = currentUser ?? _employees.first;
    final pLat = lat ?? _zone.lat;
    final pLng = lng ?? _zone.lng;
    final dist = haversineMeters(pLat, pLng, _zone.lat, _zone.lng);
    final within = dist <= _zone.radiusMeters;
    final reason = outsideReason.trim();
    if (!within && reason.isEmpty) {
      throw Exception('أنت خارج نطاق الشركة المحدد (${_zone.name}). المسافة الحالية: $dist م والمسموح: ${_zone.radiusMeters} م. يرجى كتابة السبب لإرسال طلب حضور استثنائي.');
    }
    final now = DateTime.now();
    final today = now.toIso8601String().substring(0, 10);
    _attendance = [
      {
        'id': _attendance.length + 1,
        'employee_id': u.id,
        'employee_name': u.fullName,
        'job_title': u.jobTitle,
        'avatar_color': u.avatarColor,
        'work_date': today,
        'check_in': now.toIso8601String(),
        'check_out': null,
        'status': within ? 'present' : 'pending_approval',
        'work_minutes': 0,
        'check_in_lat': pLat,
        'check_in_lng': pLng,
        'distance_meters': dist,
        'within_zone': within,
        'zone_name': _zone.name,
        'approval_status': within ? 'approved' : 'pending',
        'outside_reason': reason,
        'review_note': '',
        'notes': '',
      },
      ..._attendance.where((a) => !(a['employee_id'] == u.id && a['work_date'] == today)),
    ];
    if (!within) {
      _notifications = [
        {
          'id': _nextNotifId++,
          'title': 'طلب حضور خارج النطاق — ${u.fullName}',
          'body': 'المسافة: $dist م • السبب: $reason',
          'kind': 'attendance',
          'reference_id': _attendance.first['id'],
          'is_read': false,
          'created_at': now.toIso8601String(),
        },
        ..._notifications,
      ];
      return 'تم إرسال طلب الحضور خارج النطاق للمراجعة ($dist م) وسيتم إشعار الإدارة والمحاسب.';
    }
    return 'تم تسجيل الحضور داخل نطاق الشركة بنجاح ($dist م)';
  }

  String reviewOutsideAttendance(int attendanceId, {required String decision, String reviewNote = ''}) {
    final idx = _attendance.indexWhere((a) => a['id'] == attendanceId);
    if (idx < 0) return 'سجل الحضور غير موجود';
    final copy = Map<String, dynamic>.from(_attendance[idx]);
    copy['approval_status'] = decision == 'approve' ? 'approved' : 'rejected';
    copy['status'] = decision == 'approve' ? 'present' : 'absent';
    copy['review_note'] = reviewNote;
    _attendance[idx] = copy;
    return decision == 'approve'
        ? 'تمت الموافقة واعتماد وقت الحضور الحقيقي'
        : 'تم الرفض وتسجيل اليوم كغياب';
  }

  String checkOut() {
    final u = currentUser ?? _employees.first;
    final now = DateTime.now();
    final today = now.toIso8601String().substring(0, 10);
    final idx = _attendance.indexWhere((a) => a['employee_id'] == u.id && a['work_date'] == today);
    if (idx >= 0) {
      final copy = Map<String, dynamic>.from(_attendance[idx]);
      copy['check_out'] = now.toIso8601String();
      _attendance[idx] = copy;
    }
    return 'تم تسجيل الانصراف بنجاح';
  }

  bool _isRequestManager(Employee? u) {
    if (u == null) return false;
    if (u.isManager) return true;
    return _departments.any((d) => d.managerId == u.id);
  }

  List<InternalRequest> getInternalRequests() {
    final u = currentUser;
    if (_isRequestManager(u)) {
      return _internalRequests.map(InternalRequest.fromJson).toList();
    }
    return _internalRequests
        .where((r) => r['created_by'] == u?.id || r['creator_name'] == u?.fullName)
        .map(InternalRequest.fromJson)
        .toList();
  }

  InternalRequest createInternalRequest(Map<String, dynamic> p) {
    final fromD = _departments.where((d) => d.id == p['from_department_id']).firstOrNull;
    final toD = _departments.where((d) => d.id == p['to_department_id']).firstOrNull;
    final raw = <String, dynamic>{
      'id': _nextReqId++,
      'request_number': 'REQ-${300 + _nextReqId}',
      'title': p['title'],
      'description': p['description'],
      'request_type': p['request_type'] ?? 'spare_part',
      'priority': p['priority'] ?? 'medium',
      'status': 'pending',
      'from_department_id': fromD?.id,
      'from_department_name': fromD?.name ?? '',
      'to_department_id': toD?.id,
      'to_department_name': toD?.name ?? '',
      'created_by': currentUser?.id,
      'creator_name': currentUser?.fullName ?? 'موظف',
      'transfer_history': <Map<String, dynamic>>[],
      'resolution_note': '',
      'created_at': DateTime.now().toIso8601String(),
    };
    _internalRequests = [raw, ..._internalRequests];
    return InternalRequest.fromJson(raw);
  }

  InternalRequest updateInternalRequestStatus(
    int id,
    String status, {
    String resolutionNote = '',
    String rejectionReason = '',
    int? assignedTo,
  }) {
    final idx = _internalRequests.indexWhere((r) => r['id'] == id);
    final copy = Map<String, dynamic>.from(_internalRequests[idx]);
    final hist = List<Map<String, dynamic>>.from(copy['transfer_history'] as List<dynamic>? ?? []);
    final now = DateTime.now().toIso8601String();
    final actor = currentUser?.fullName ?? 'مدير';
    final reason = rejectionReason.trim().isNotEmpty ? rejectionReason.trim() : resolutionNote.trim();

    copy['status'] = status;
    if (reason.isNotEmpty) copy['resolution_note'] = reason;

    if (assignedTo != null) {
      final emp = _employees.where((e) => e.id == assignedTo).firstOrNull;
      copy['assigned_to'] = assignedTo;
      copy['assigned_to_name'] = emp?.fullName ?? '';
    }

    if (status == 'in_progress') {
      copy['approved_by'] = currentUser?.id;
      copy['approved_by_name'] = actor;
      copy['approved_at'] = now;
      hist.add({'from': _internalRequests[idx]['status'] ?? 'pending', 'to': 'in_progress', 'by': actor, 'reason': reason.isNotEmpty ? reason : 'تمت الموافقة وبدء التنفيذ', 'at': now});
    } else if (status == 'fulfilled') {
      copy['completed_at'] = now;
      copy['approved_by'] ??= currentUser?.id;
      copy['approved_by_name'] ??= actor;
      hist.add({'from': _internalRequests[idx]['status'] ?? 'pending', 'to': 'fulfilled', 'by': actor, 'reason': reason.isNotEmpty ? reason : 'تم تنفيذ الطلب', 'at': now});
    } else if (status == 'rejected') {
      copy['rejection_reason'] = reason;
      hist.add({'from': _internalRequests[idx]['status'] ?? 'pending', 'to': 'rejected', 'by': actor, 'reason': reason, 'at': now});
    }
    copy['transfer_history'] = hist;
    _internalRequests[idx] = copy;

    if (status == 'in_progress' || status == 'fulfilled' || status == 'rejected') {
      final title = status == 'in_progress'
          ? 'تمت الموافقة على طلبك (${copy['request_number']}) وجاري التنفيذ'
          : status == 'fulfilled'
              ? 'تم تنفيذ طلبك (${copy['request_number']})'
              : 'تم رفض طلبك (${copy['request_number']})';
      _notifications = [
        {
          'id': _nextNotifId++,
          'title': title,
          'body': reason.isNotEmpty ? reason : '${copy['title']}',
          'kind': 'request',
          'reference_id': id,
          'is_read': false,
          'created_at': now,
        },
        ..._notifications,
      ];
    }
    return InternalRequest.fromJson(copy);
  }

  InternalRequest transferInternalRequest(int id, int toDeptId, String reason) {
    final idx = _internalRequests.indexWhere((r) => r['id'] == id);
    final copy = Map<String, dynamic>.from(_internalRequests[idx]);
    final target = _departments.firstWhere((d) => d.id == toDeptId);
    final hist = List<Map<String, dynamic>>.from(copy['transfer_history'] as List<dynamic>? ?? []);
    hist.add({
      'from': copy['to_department_name'] ?? '',
      'to': target.name,
      'by': currentUser?.fullName ?? 'مدير',
      'reason': reason,
      'at': DateTime.now().toIso8601String(),
    });
    copy['to_department_id'] = target.id;
    copy['to_department_name'] = target.name;
    copy['status'] = 'transferred';
    copy['transfer_history'] = hist;
    _internalRequests[idx] = copy;
    return InternalRequest.fromJson(copy);
  }

  List<LeaveRequest> getLeaves() => _leaves.map(LeaveRequest.fromJson).toList();

  final Map<String, Map<String, dynamic>> _schedulePlans = {};
  final List<Map<String, dynamic>> _scheduleRequests = [];

  Map<String, dynamic> getAttendanceSchedule({String? startDate, int days = 7}) {
    final start = startDate != null
        ? DateTime.parse('${startDate.substring(0, 10)}T00:00:00Z')
        : DateTime.now();
    final dates = List.generate(
      days.clamp(1, 31),
      (i) => start.add(Duration(days: i)).toIso8601String().substring(0, 10),
    );
    final u = currentUser;
    final canEdit = u != null && (u.isManager || u.can('approve_leaves') || u.can('manage_schedule'));

    final rows = _employees.where((e) => e.role != 'client').map((emp) {
      final cells = <String, Map<String, dynamic>>{};
      for (final dt in dates) {
        final key = '${emp.id}_$dt';
        final rec = _attendance
            .where((a) => a['employee_id'] == emp.id && a['work_date'] == dt)
            .firstOrNull;
        final plan = _schedulePlans[key];
        final pendingReq = _scheduleRequests.where((sr) {
          if (sr['employee_id'] != emp.id) return false;
          if (sr['status'] != 'pending_peer' && sr['status'] != 'pending_manager') return false;
          final sDates = (sr['selected_dates'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
          return sDates.contains(dt);
        }).firstOrNull;
        final hasPendingLeave = _leaves.any((l) {
          if (l['employee_id'] != emp.id || l['status'] != 'pending') return false;
          final sDates = (l['selected_dates'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
          if (sDates.isNotEmpty) return sDates.contains(dt);
          return dt.compareTo(l['start_date'] as String) >= 0 && dt.compareTo(l['end_date'] as String) <= 0;
        });

        if (rec != null) {
          cells[dt] = {
            'status': rec['status'],
            'plan_status': plan?['plan_status'] ?? '',
            'shift_start': plan?['shift_start'] ?? '',
            'note': canEdit ? (rec['notes'] ?? plan?['note'] ?? '') : '',
          };
        } else if (pendingReq != null) {
          final t = pendingReq['request_type'];
          cells[dt] = {
            'status': t == 'late' ? 'pending_late' : t == 'swap' ? 'pending_swap' : 'pending_leave',
            'plan_status': plan?['plan_status'] ?? '',
            'shift_start': plan?['shift_start'] ?? '',
            'note': canEdit ? (plan?['note'] ?? '') : '',
          };
        } else if (hasPendingLeave) {
          cells[dt] = {
            'status': 'pending_leave',
            'plan_status': plan?['plan_status'] ?? '',
            'shift_start': plan?['shift_start'] ?? '',
            'note': '',
          };
        } else if (plan != null) {
          cells[dt] = {
            'status': plan['plan_status'],
            'plan_status': plan['plan_status'],
            'shift_start': plan['shift_start'] ?? '',
            'note': canEdit ? (plan['note'] ?? '') : '',
          };
        } else {
          cells[dt] = {'status': 'none', 'plan_status': '', 'shift_start': '', 'note': ''};
        }
      }
      return {
        'id': emp.id,
        'full_name': emp.fullName,
        'job_title': emp.jobTitle,
        'avatar_color': emp.avatarColor,
        'department_name': emp.departmentName ?? '',
        'cells': cells,
      };
    }).toList();

    return {'dates': dates, 'canEdit': canEdit, 'rows': rows};
  }

  String updateScheduleCell({
    required int employeeId,
    required String workDate,
    required String status,
    String shiftStart = '',
    String note = '',
  }) {
    final key = '${employeeId}_$workDate';
    if (status == 'work' || status == 'off' || status == 'late_approved') {
      _schedulePlans[key] = {
        'plan_status': status,
        'shift_start': shiftStart,
        'note': note,
      };
      return 'تم تحديث خطة اليوم ($workDate) في الجدول بنجاح';
    }
    final emp = _employees.where((e) => e.id == employeeId).firstOrNull;
    final idx = _attendance.indexWhere((a) => a['employee_id'] == employeeId && a['work_date'] == workDate);
    final nextRec = <String, dynamic>{
      'id': idx >= 0 ? _attendance[idx]['id'] : _attendance.length + 1,
      'employee_id': employeeId,
      'employee_name': emp?.fullName ?? 'موظف',
      'job_title': emp?.jobTitle ?? '',
      'avatar_color': emp?.avatarColor ?? '#0F766E',
      'work_date': workDate,
      'check_in': idx >= 0 ? _attendance[idx]['check_in'] : null,
      'check_out': idx >= 0 ? _attendance[idx]['check_out'] : null,
      'status': status,
      'work_minutes': 0,
      'within_zone': true,
      'approval_status': 'approved',
      'notes': note,
    };
    if (idx >= 0) {
      _attendance[idx] = nextRec;
    } else {
      _attendance = [..._attendance, nextRec];
    }
    if (status == 'leave' || status == 'absent') {
      _schedulePlans[key] = {'plan_status': status, 'shift_start': shiftStart, 'note': note};
    }
    return 'تم تحديث حالة اليوم ($workDate) في الجدول بنجاح';
  }

  String bulkFillSchedule({
    required int employeeId,
    required String startDate,
    required int days,
    required List<int> offWeekdays,
    String shiftStart = '09:00',
  }) {
    final start = DateTime.parse('${startDate.substring(0, 10)}T00:00:00Z');
    for (var i = 0; i < days.clamp(1, 31); i++) {
      final d = start.add(Duration(days: i));
      final iso = d.toIso8601String().substring(0, 10);
      final jsDay = d.weekday % 7; // Sun=0..Fri=5,Sat=6
      final isOff = offWeekdays.contains(jsDay);
      _schedulePlans['${employeeId}_$iso'] = {
        'plan_status': isOff ? 'off' : 'work',
        'shift_start': isOff ? '' : shiftStart,
        'note': '',
      };
    }
    return 'تم تنسيق $days يوماً بنجاح للموظف';
  }

  List<Map<String, dynamic>> getScheduleRequests() {
    final u = currentUser;
    final isMgr = u != null && (u.isManager || u.can('approve_leaves') || u.can('manage_schedule'));
    return _scheduleRequests
        .where((r) => isMgr || r['employee_id'] == u?.id || r['target_employee_id'] == u?.id)
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
  }

  Map<String, dynamic> createScheduleRequest(Map<String, dynamic> p) {
    final u = currentUser ?? _employees.first;
    final reqType = (p['request_type'] as String?) ?? 'leave';
    final dates = ((p['selected_dates'] as List<dynamic>?) ?? [])
        .map((e) => e.toString().substring(0, 10))
        .toSet()
        .toList()
      ..sort();
    final targetId = p['target_employee_id'] as int?;
    final targetEmp = targetId == null ? null : _employees.where((e) => e.id == targetId).firstOrNull;
    final req = <String, dynamic>{
      'id': _scheduleRequests.length + 1,
      'employee_id': u.id,
      'employee_name': u.fullName,
      'avatar_color': u.avatarColor,
      'request_type': reqType,
      'selected_dates': dates,
      'target_employee_id': targetId,
      'target_employee_name': targetEmp?.fullName,
      'swap_date': (p['swap_date'] as String?) ?? (dates.isNotEmpty ? dates.first : ''),
      'expected_time': (p['expected_time'] as String?) ?? '',
      'approved_time': '',
      'reason': (p['reason'] as String?) ?? '',
      'status': reqType == 'swap' ? 'pending_peer' : 'pending_manager',
      'peer_note': '',
      'review_note': '',
      'created_at': DateTime.now().toIso8601String(),
    };
    _scheduleRequests.insert(0, req);
    return Map<String, dynamic>.from(req);
  }

  Map<String, dynamic> reviewSwapAsPeer(int id, {required String decision, String peerNote = ''}) {
    final idx = _scheduleRequests.indexWhere((r) => r['id'] == id);
    if (idx < 0) return {};
    _scheduleRequests[idx] = {
      ..._scheduleRequests[idx],
      'status': decision == 'approved' ? 'pending_manager' : 'rejected',
      'peer_note': peerNote,
    };
    return Map<String, dynamic>.from(_scheduleRequests[idx]);
  }

  Map<String, dynamic> reviewScheduleRequest(
    int id, {
    required String status,
    List<String>? approvedDates,
    String? approvedTime,
    String? swapDate,
    String reviewNote = '',
  }) {
    final idx = _scheduleRequests.indexWhere((r) => r['id'] == id);
    if (idx < 0) return {};
    final cur = _scheduleRequests[idx];
    final finalDates = (status == 'approved' && approvedDates != null && approvedDates.isNotEmpty)
        ? (List<String>.from(approvedDates)..sort())
        : List<String>.from(cur['selected_dates'] as List<dynamic>? ?? []);
    final nextTime = approvedTime ?? (cur['expected_time'] as String? ?? '');
    final nextSwap = swapDate ?? (cur['swap_date'] as String? ?? '');
    _scheduleRequests[idx] = {
      ...cur,
      'status': status,
      'selected_dates': finalDates,
      'approved_time': nextTime,
      'swap_date': nextSwap,
      'review_note': reviewNote,
    };
    if (status == 'approved') {
      final empId = cur['employee_id'] as int;
      final t = cur['request_type'] as String;
      if (t == 'leave') {
        for (final dt in finalDates) {
          updateScheduleCell(employeeId: empId, workDate: dt, status: 'leave', note: 'إجازة معتمدة');
        }
      } else if (t == 'late') {
        for (final dt in finalDates) {
          updateScheduleCell(
            employeeId: empId,
            workDate: dt,
            status: 'late_approved',
            shiftStart: nextTime,
            note: 'تأخر معتمد $nextTime',
          );
        }
      } else if (t == 'swap' && cur['target_employee_id'] != null) {
        final colId = cur['target_employee_id'] as int;
        final d1 = finalDates.isNotEmpty ? finalDates.first : '';
        final d2 = nextSwap.isNotEmpty ? nextSwap : d1;
        if (d1.isNotEmpty) {
          updateScheduleCell(employeeId: empId, workDate: d1, status: 'work', shiftStart: '09:00', note: 'تبديل معتمد');
          updateScheduleCell(employeeId: colId, workDate: d1, status: 'off', note: 'تبديل معتمد');
          updateScheduleCell(employeeId: empId, workDate: d2, status: 'off', note: 'تبديل معتمد');
          updateScheduleCell(employeeId: colId, workDate: d2, status: 'work', shiftStart: '09:00', note: 'تبديل معتمد');
        }
      }
    }
    return Map<String, dynamic>.from(_scheduleRequests[idx]);
  }

  LeaveRequest createLeave(Map<String, dynamic> p) {
    final u = currentUser ?? _employees.first;
    final selected = (p['selected_dates'] as List<dynamic>?)
            ?.map((e) => e.toString().substring(0, 10))
            .toSet()
            .toList() ??
        <String>[];
    selected.sort();
    final start = selected.isNotEmpty ? selected.first : (p['start_date'] ?? DateTime.now().toIso8601String().substring(0, 10)).toString();
    final end = selected.isNotEmpty ? selected.last : (p['end_date'] ?? start).toString();
    final finalDates = selected.isNotEmpty ? selected : [start];
    final raw = <String, dynamic>{
      'id': _nextLeaveId++,
      'employee_id': u.id,
      'employee_name': u.fullName,
      'department_name': u.departmentName ?? 'الدعم الفني والصيانة',
      'leave_type': p['leave_type'],
      'start_date': start,
      'end_date': end,
      'selected_dates': finalDates,
      'reason': p['reason'],
      'status': 'pending',
      'reviewer_name': null,
      'review_note': '',
    };
    _leaves = [raw, ..._leaves];
    return LeaveRequest.fromJson(raw);
  }

  LeaveRequest reviewLeave(int id, String status, String note, {List<String>? approvedDates}) {
    final idx = _leaves.indexWhere((l) => l['id'] == id);
    final copy = Map<String, dynamic>.from(_leaves[idx]);
    final prevDates = (copy['selected_dates'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [copy['start_date'] as String];
    final finalDates = (status == 'approved' && approvedDates != null && approvedDates.isNotEmpty)
        ? (List<String>.from(approvedDates)..sort())
        : prevDates;
    copy['status'] = status;
    copy['start_date'] = finalDates.first;
    copy['end_date'] = finalDates.last;
    copy['selected_dates'] = finalDates;
    copy['review_note'] = note;
    copy['reviewer_name'] = currentUser?.fullName ?? 'المدير';
    _leaves[idx] = copy;

    if (status == 'approved') {
      for (final dt in finalDates) {
        updateScheduleCell(
          employeeId: copy['employee_id'] as int,
          workDate: dt,
          status: 'leave',
          note: 'إجازة معتمدة',
        );
      }
    }
    return LeaveRequest.fromJson(copy);
  }

  (int, List<AppNotification>) getNotifications() {
    final unread = _notifications.where((n) => n['is_read'] == false).length;
    return (unread, _notifications.map(AppNotification.fromJson).toList());
  }

  void markRead(int id) {
    final idx = _notifications.indexWhere((n) => n['id'] == id);
    if (idx >= 0) _notifications[idx]['is_read'] = true;
  }

  void markAllRead() {
    for (final n in _notifications) {
      n['is_read'] = true;
    }
  }

  // --- v2.8.0: Client Portal, Compressed Media Retention & Backup Manifest ---
  int _retentionDays = 60;
  int _warnDays = 7;
  final List<ClientBranch> _clientBranches = [
    const ClientBranch(id: 1, name: 'فرع وسط البلد', address: 'شارع طلعت حرب، القاهرة', lat: 30.0628, lng: 31.2492),
    const ClientBranch(id: 2, name: 'فرع المعادي', address: 'شارع 9، المعادي، القاهرة', lat: 29.9602, lng: 31.2569),
  ];
  final List<ClientContact> _clientContacts = [
    const ClientContact(id: 1, fullName: 'مصطفى كامل', phone: '+20 100 333 4455', roleLabel: 'مدير فرع وسط البلد', branchName: 'فرع وسط البلد'),
    const ClientContact(id: 2, fullName: 'رانيا محمود', phone: '+20 100 666 7788', roleLabel: 'مسؤولة فرع المعادي', branchName: 'فرع المعادي'),
  ];
  final List<Map<String, dynamic>> _clientMedia = [
    {
      'media_id': 1,
      'ticket_number': 'TK-2041',
      'ticket_title': 'توقف خادم البريد الداخلي — فرع وسط البلد',
      'client_name': 'شركة النيل المالية',
      'branch_name': 'فرع وسط البلد',
      'requested_by': 'هشام عبدالحميد',
      'accepted_by': 'سارة العلي',
      'technician_name': 'عمر فاروق',
      'file_name': 'ups_fault_compressed.jpg',
      'size_bytes': 124800,
      'created_at': DateTime.now().subtract(const Duration(days: 57)).toIso8601String(),
      'expires_at': DateTime.now().add(const Duration(days: 3)).toIso8601String(),
      'deleted': false,
    },
  ];

  String scanNearby({double radiusKm = 3}) {
    final alerts = getMapOverview()['nearbyAlerts'] as List<NearbyAlert>;
    if (alerts.isEmpty) return 'لا توجد حالات قرب جديدة تحتاج إرسال تنبيه';
    for (final a in alerts) {
      _notifications = [
        {
          'id': _nextNotifId++,
          'title': 'تنبيه قرب: ${a.technicianName} (${a.availabilityLabel})',
          'body': 'على بُعد ${a.distanceKm} كم من المهمة ${a.ticketNumber}: ${a.ticketTitle}',
          'kind': 'nearby',
          'reference_id': a.ticketId,
          'is_read': false,
          'created_at': DateTime.now().toIso8601String(),
        },
        ..._notifications,
      ];
    }
    return 'تم إرسال ${alerts.length} تنبيه قرب للمديرين (بما يشمل الموظفين المتاحين أو في إجازة)';
  }

  Map<String, dynamic> getClientProfile() => {
        'company_name': 'شركة النيل المالية',
        'branch_count': _clientBranches.length,
        'branches': List<ClientBranch>.from(_clientBranches),
        'contacts': List<ClientContact>.from(_clientContacts),
      };

  ClientBranch addClientBranch({required String name, String address = ''}) {
    final b = ClientBranch(id: _clientBranches.length + 1, name: name, address: address);
    _clientBranches.add(b);
    return b;
  }

  ClientContact addClientContact({required String fullName, String phone = '', String roleLabel = 'مسؤول فرع'}) {
    final c = ClientContact(id: _clientContacts.length + 1, fullName: fullName, phone: phone, roleLabel: roleLabel);
    _clientContacts.add(c);
    return c;
  }

  List<Map<String, dynamic>> getClientTickets() {
    return _tickets.map((t) {
      final mediaCount = _clientMedia.where((m) => m['ticket_number'] == t['ticket_number'] && m['deleted'] != true).length;
      return {
        'id': t['id'],
        'ticket_number': t['ticket_number'],
        'title': t['title'],
        'description': t['description'],
        'priority': t['priority'],
        'status': t['status'],
        'field_status': t['field_status'],
        'client_branch_name': t['client_address'] ?? 'فرع وسط البلد',
        'accepted_by_name': t['supervisor_name'] ?? 'لم يُقبل بعد',
        'technician_name': t['assignee_name'] ?? 'غير مسند',
        'media_count': mediaCount,
        'created_at': t['created_at'],
      };
    }).toList();
  }

  String createClientTicket(Map<String, dynamic> p) {
    final branchName = (p['branch_name'] ?? 'فرع وسط البلد').toString();
    final created = createTicket({
      'title': p['title'] ?? '',
      'description': p['description'] ?? '',
      'requester_name': 'شركة النيل المالية',
      'client_address': branchName,
      'priority': p['priority'] ?? 'medium',
      'category': 'طلب صيانة عميل',
    });
    final atts = (p['attachments'] as List<dynamic>? ?? []);
    for (final a in atts) {
      if (a is Map) {
        _clientMedia.add({
          'media_id': _clientMedia.length + 1,
          'ticket_number': created.ticketNumber,
          'ticket_title': created.title,
          'client_name': 'شركة النيل المالية',
          'branch_name': branchName,
          'requested_by': currentUser?.fullName ?? 'عميل',
          'accepted_by': 'لم يُقبل بعد',
          'technician_name': 'غير مسند',
          'file_name': a['file_name'] ?? 'fault_compressed.jpg',
          'size_bytes': a['size_bytes'] ?? 96000,
          'created_at': DateTime.now().toIso8601String(),
          'expires_at': DateTime.now().add(Duration(days: _retentionDays)).toIso8601String(),
          'deleted': false,
        });
      }
    }
    return 'تم إرسال طلب الصيانة (${created.ticketNumber}) بنجاح وسيتم متابعته من قِبل الفريق الفني.';
  }

  MediaStats getMediaStats() {
    final active = _clientMedia.where((m) => m['deleted'] != true).toList();
    final now = DateTime.now();
    final warnAt = now.add(Duration(days: _warnDays));
    final expiring = active.where((m) => DateTime.parse(m['expires_at'] as String).isBefore(warnAt)).toList();
    final expired = active.where((m) => DateTime.parse(m['expires_at'] as String).isBefore(now)).toList();
    return MediaStats(
      retentionDays: _retentionDays,
      warnDays: _warnDays,
      maxFileBytes: 512000,
      totalFiles: active.length,
      totalBytes: active.fold<int>(0, (s, m) => s + (m['size_bytes'] as int)),
      expiringSoonCount: expiring.length,
      expiringSoonBytes: expiring.fold<int>(0, (s, m) => s + (m['size_bytes'] as int)),
      expiredCount: expired.length,
      cleanedCount: _clientMedia.where((m) => m['deleted'] == true).length,
    );
  }

  String saveMediaSettings({required int retentionDays, required int warnDays}) {
    _retentionDays = retentionDays;
    _warnDays = warnDays;
    return 'تم حفظ إعدادات الاحتفاظ بالصور ($_retentionDays يوماً، والتنبيه قبل $_warnDays أيام).';
  }

  String notifyExpiringMedia() {
    final stats = getMediaStats();
    final kb = (stats.expiringSoonBytes / 1024).round();
    _notifications = [
      {
        'id': _nextNotifId++,
        'title': 'تذكير: أرشفة الصور قبل حذف الذاكرة',
        'body': 'يوجد ${stats.expiringSoonCount} صورة ($kb KB) تقترب من الانتهاء. يُنصح بأخذ نسخة احتياطية مؤرشفة الآن.',
        'kind': 'info',
        'reference_id': null,
        'is_read': false,
        'created_at': DateTime.now().toIso8601String(),
      },
      ..._notifications,
    ];
    return 'تم إرسال تنبيه أرشفة لمدير النظام (${stats.expiringSoonCount} ملفات).';
  }

  Map<String, dynamic> getBackupManifest() {
    final active = _clientMedia.where((m) => m['deleted'] != true).toList();
    final archive = <String, Map<String, List<Map<String, dynamic>>>>{};
    for (final m in active) {
      final dateKey = (m['created_at'] as String).substring(0, 10);
      final branchKey = (m['branch_name'] ?? 'فرع غير محدد') as String;
      archive.putIfAbsent(dateKey, () => {});
      archive[dateKey]!.putIfAbsent(branchKey, () => []);
      archive[dateKey]![branchKey]!.add(m);
    }
    return {
      'generated_at': DateTime.now().toIso8601String(),
      'total_files': active.length,
      'archive': archive,
    };
  }

  String cleanupExpiredMedia() {
    final now = DateTime.now();
    int cleaned = 0;
    for (final m in _clientMedia) {
      if (m['deleted'] != true && DateTime.parse(m['expires_at'] as String).isBefore(now)) {
        m['deleted'] = true;
        cleaned++;
      }
    }
    return 'تم تنظيف $cleaned صورة منتهية الصلاحية مع الاحتفاظ الكامل بجميع بيانات المهام والتقارير.';
  }

  // v2.17.0: Inventory, Client E-Signature & Rating, Device Token, Backup
  final List<Map<String, dynamic>> _inventory = [
    {'id': 1, 'sku': 'SP-PSU-650', 'name': 'وحدة طاقة Power Supply 650W', 'category': 'قطع غيار خوادم', 'quantity': 2, 'min_quantity': 3, 'unit_price': 1450, 'unit_label': 'قطعة', 'is_low_stock': true},
    {'id': 2, 'sku': 'SP-CAB-CAT6', 'name': 'كابل شبكة Cat6 (لفة 100م)', 'category': 'شبكات', 'quantity': 8, 'min_quantity': 2, 'unit_price': 950, 'unit_label': 'لفة', 'is_low_stock': false},
    {'id': 3, 'sku': 'SP-AP-WIFI6', 'name': 'نقطة اتصال Wi-Fi 6 داخلية', 'category': 'شبكات', 'quantity': 1, 'min_quantity': 2, 'unit_price': 3100, 'unit_label': 'جهاز', 'is_low_stock': true},
  ];
  int _nextInvId = 4;

  Map<String, dynamic> getInventory({bool lowOnly = false}) {
    final mapped = _inventory.map((i) {
      final qty = (i['quantity'] as num).toInt();
      final minQty = (i['min_quantity'] as num).toInt();
      return {...i, 'is_low_stock': qty <= minQty};
    }).toList();
    final filtered = lowOnly ? mapped.where((i) => i['is_low_stock'] == true).toList() : mapped;
    return {
      'items': filtered,
      'low_stock_count': mapped.where((i) => i['is_low_stock'] == true).length,
    };
  }

  Map<String, dynamic> createInventoryItem({
    required String name,
    String sku = '',
    int quantity = 0,
    int minQuantity = 3,
    double unitPrice = 0,
  }) {
    final item = {
      'id': _nextInvId++,
      'sku': sku.isEmpty ? 'SP-DEMO-$_nextInvId' : sku.toUpperCase(),
      'name': name,
      'category': 'قطع غيار',
      'quantity': quantity,
      'min_quantity': minQuantity,
      'unit_price': unitPrice,
      'unit_label': 'قطعة',
      'is_low_stock': quantity <= minQuantity,
    };
    _inventory.insert(0, item);
    return {'item': item};
  }

  Map<String, dynamic> adjustInventory(int id, int delta) {
    final idx = _inventory.indexWhere((i) => i['id'] == id);
    if (idx == -1) return {'message': 'الصنف غير موجود'};
    final old = _inventory[idx];
    final nextQty = ((old['quantity'] as num).toInt() + delta).clamp(0, 999999);
    final minQty = (old['min_quantity'] as num).toInt();
    final updated = {...old, 'quantity': nextQty, 'is_low_stock': nextQty <= minQty};
    _inventory[idx] = updated;
    return {
      'item': updated,
      'suggest_purchase': nextQty <= minQty,
      'message': nextQty <= minQty ? 'وصل للحد الأدنى — يُنصح بطلب شراء' : 'تم تحديث رصيد المخزون',
    };
  }

  Map<String, dynamic> signAndRateTicket(
    int ticketId, {
    required int rating,
    required String signatureText,
    String feedback = '',
  }) {
    final idx = _tickets.indexWhere((t) => t['id'] == ticketId);
    if (idx != -1) {
      _tickets[idx]['client_rating'] = rating;
      _tickets[idx]['client_feedback'] = feedback;
      _tickets[idx]['client_signature'] = signatureText;
      _tickets[idx]['signed_at'] = DateTime.now().toIso8601String();
    }
    return {'message': 'تم حفظ التوقيع الإلكتروني وتقييم الخدمة بنجاح'};
  }

  Map<String, dynamic> registerDeviceToken(String token, {String platform = 'android'}) {
    return {'saved': true, 'platform': platform};
  }

  Map<String, dynamic> createAdminBackup() {
    return {'backed_up': false, 'in_memory': true, 'message': 'الوضع التجريبي — لا يوجد ملف قاعدة بيانات على القرص'};
  }

  Map<String, dynamic> askHelp(String question, {String currentScreen = ''}) {
    // Handled natively by HelpAssistantScreen's embedded offline Arabic AI engine.
    return {};
  }

  // v2.19.0: Orders Monitor & Theme Config
  Map<String, dynamic> _themeCfg = {
    'default_theme': 'teal',
    'allowed_themes': ['teal', 'blue', 'dark', 'amber'],
    'allow_user_switch': true,
  };
  final List<Map<String, dynamic>> _monitorReports = [];

  Map<String, dynamic> getMonitorOverview() {
    final orders = _tickets.map((t) {
      final isDone = t['status'] == 'resolved' || t['status'] == 'closed';
      return {
        ...t,
        'is_overdue': !isDone && t['priority'] == 'critical',
        'is_unassigned': !isDone && t['assignee_id'] == null,
      };
    }).toList();
    return {
      'summary': {
        'total': orders.length,
        'overdue': orders.where((o) => o['is_overdue'] == true).length,
        'unassigned': orders.where((o) => o['is_unassigned'] == true).length,
        'reports_count': _monitorReports.length,
      },
      'orders': orders,
      'reports': _monitorReports,
    };
  }

  Map<String, dynamic> createMonitorReport({
    required int ticketId,
    required String summary,
    String severity = 'warning',
    String category = 'delay',
  }) {
    final t = _tickets.where((x) => x['id'] == ticketId).firstOrNull;
    _monitorReports.insert(0, {
      'id': _monitorReports.length + 1,
      'ticket_id': ticketId,
      'ticket_number': t?['ticket_number'] ?? '',
      'severity': severity,
      'category': category,
      'summary': summary,
      'reporter_name': currentUser?.fullName ?? 'مراقب الطلبات',
    });
    return {'message': 'تم إرسال تقرير المراقبة وتنبيه المديرين (تجريبي)'};
  }

  Map<String, dynamic> getThemeConfig() => {'config': _themeCfg};

  Map<String, dynamic> saveThemeConfig({
    required String defaultTheme,
    required List<String> allowedThemes,
    required bool allowUserSwitch,
  }) {
    _themeCfg = {
      'default_theme': defaultTheme,
      'allowed_themes': allowedThemes,
      'allow_user_switch': allowUserSwitch,
    };
    return {'config': _themeCfg, 'message': 'تم حفظ إعدادات قوالب التصميم بنجاح'};
  }

  // v2.20.0: Task Spare Parts Dispatch, Usage & Return Reconciliation
  final List<Map<String, dynamic>> _taskParts = [];
  int _nextTaskPartId = 1;

  Map<String, dynamic> getTicketParts(int ticketId) {
    final rows = _taskParts.where((p) => p['ticket_id'] == ticketId).toList();
    int td = 0, tu = 0, tr = 0, pr = 0;
    for (final r in rows) {
      final d = (r['dispatched_qty'] as num).toInt();
      final u = (r['used_qty'] as num).toInt();
      final ret = (d - u).clamp(0, d);
      td += d;
      tu += u;
      tr += ret;
      if (r['return_approved'] != true && ret > 0) pr += ret;
    }
    return {
      'parts': rows,
      'summary': {
        'total_dispatched': td,
        'total_used': tu,
        'total_returned': tr,
        'pending_returns': pr,
      },
    };
  }

  Map<String, dynamic> dispatchTicketPart(
    int ticketId, {
    required int inventoryItemId,
    required int dispatchedQty,
    int? assignedTo,
    String note = '',
  }) {
    final idx = _inventory.indexWhere((i) => i['id'] == inventoryItemId);
    if (idx == -1) throw Exception('الصنف غير موجود في المخزون');
    final inv = _inventory[idx];
    final stock = (inv['quantity'] as num).toInt();
    if (stock < dispatchedQty) {
      throw Exception('الرصيد المتاح ($stock) غير كافٍ لصرف $dispatchedQty');
    }
    _inventory[idx] = {...inv, 'quantity': stock - dispatchedQty};
    final emp = assignedTo == null ? null : _employees.where((e) => e.id == assignedTo).firstOrNull;
    _taskParts.add({
      'id': _nextTaskPartId++,
      'ticket_id': ticketId,
      'inventory_item_id': inventoryItemId,
      'sku': inv['sku'],
      'item_name': inv['name'],
      'unit_label': inv['unit_label'] ?? 'قطعة',
      'assigned_to': assignedTo,
      'assigned_name': emp?.fullName,
      'is_shared': assignedTo == null,
      'dispatched_qty': dispatchedQty,
      'used_qty': 0,
      'returned_qty': dispatchedQty,
      'return_approved': false,
      'note': note,
    });
    return {
      ...getTicketParts(ticketId),
      'message': 'تم صرف $dispatchedQty من «${inv['name']}» للمهمة',
    };
  }

  Map<String, dynamic> recordTicketPartsUsage(
    int ticketId, {
    required List<Map<String, dynamic>> usages,
  }) {
    for (final u in usages) {
      final pid = (u['part_id'] as num?)?.toInt();
      final idx = _taskParts.indexWhere((p) => p['id'] == pid && p['ticket_id'] == ticketId);
      if (idx == -1) continue;
      final row = _taskParts[idx];
      final disp = (row['dispatched_qty'] as num).toInt();
      final used = ((u['used_qty'] as num?)?.toInt() ?? 0).clamp(0, disp);
      _taskParts[idx] = {
        ...row,
        'used_qty': used,
        'returned_qty': disp - used,
        'note': (u['note'] as String?) ?? row['note'],
      };
    }
    return {
      ...getTicketParts(ticketId),
      'message': 'تم تسجيل قطع الغيار المستخدمة وحساب الراجع تلقائياً',
    };
  }

  Map<String, dynamic> approveTicketPartsReturn(int ticketId) {
    int restored = 0;
    for (int i = 0; i < _taskParts.length; i++) {
      final row = _taskParts[i];
      if (row['ticket_id'] != ticketId || row['return_approved'] == true) continue;
      final ret = ((row['dispatched_qty'] as num).toInt() - (row['used_qty'] as num).toInt()).clamp(0, 99999);
      if (ret > 0) {
        final invIdx = _inventory.indexWhere((it) => it['id'] == row['inventory_item_id']);
        if (invIdx != -1) {
          final inv = _inventory[invIdx];
          _inventory[invIdx] = {...inv, 'quantity': (inv['quantity'] as num).toInt() + ret};
        }
        restored += ret;
      }
      _taskParts[i] = {...row, 'returned_qty': ret, 'return_approved': true};
    }
    return {
      'returned_added_to_stock': restored,
      ...getTicketParts(ticketId),
      'message': restored > 0
          ? 'تم اعتماد المطابقة وإرجاع $restored قطعة إلى رصيد المخزون'
          : 'تم اعتماد مطابقة قطع الغيار (لا يوجد مرتجع)',
    };
  }

  Map<String, dynamic> getTicketTimeReport(int ticketId) {
    final t = _tickets.where((x) => x['id'] == ticketId).firstOrNull;
    final exp = (t?['expected_minutes'] as num?)?.toInt() ?? 60;
    int minsBetween(String? a, String? b) {
      if (a == null || b == null || a.isEmpty || b.isEmpty) return 0;
      final da = DateTime.tryParse(a);
      final db = DateTime.tryParse(b);
      if (da == null || db == null) return 0;
      final diff = db.difference(da).inMinutes;
      return diff > 0 ? diff : 0;
    }

    final outbound = minsBetween(t?['started_trip_at'] as String?, t?['arrived_at'] as String?);
    final waitBefore = minsBetween(t?['arrived_at'] as String?, t?['work_started_at'] as String?);
    final workActual = minsBetween(t?['work_started_at'] as String?, (t?['completed_at'] ?? t?['resolved_at']) as String?);
    final wrapAfter = minsBetween(t?['completed_at'] as String?, t?['departed_at'] as String?);
    final overhead = waitBefore + wrapAfter;
    final total = outbound + overhead + workActual;

    final slice = {
      'label': 'الزيارة الأساسية',
      'visit_number': 1,
      'total_task_minutes': total,
      'travel_minutes': outbound,
      'outbound_travel_minutes': outbound,
      'return_travel_minutes': 0,
      'at_client_overhead_minutes': overhead,
      'wait_before_work_minutes': waitBefore,
      'wrap_after_work_minutes': wrapAfter,
      'actual_work_minutes': workActual,
    };
    return {
      'ticket_id': ticketId,
      'ticket_number': t?['ticket_number'] ?? '',
      'expected_minutes': exp,
      'visits_count': 1,
      'totals': slice,
      'visits': [slice],
    };
  }
}

