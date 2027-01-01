import 'dart:math' as math;

int haversineMeters(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLng = (lng2 - lng1) * math.pi / 180;
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1 * math.pi / 180) *
          math.cos(lat2 * math.pi / 180) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return (r * c).round();
}

double haversineKm(double lat1, double lng1, double lat2, double lng2) {
  return double.parse((haversineMeters(lat1, lng1, lat2, lng2) / 1000).toStringAsFixed(2));
}

class GeofenceZone {
  final int id;
  final String name;
  final String address;
  final double lat;
  final double lng;
  final int radiusMeters;

  const GeofenceZone({
    required this.id,
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
    required this.radiusMeters,
  });

  factory GeofenceZone.fromJson(Map<String, dynamic> j) => GeofenceZone(
        id: (j['id'] ?? 1) as int,
        name: (j['name'] ?? 'المقر الرئيسي للشركة') as String,
        address: (j['address'] ?? '') as String,
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        radiusMeters: (j['radius_meters'] ?? 200) as int,
      );
}

class PermissionDefinition {
  final String key;
  final String label;
  final String group;

  const PermissionDefinition({
    required this.key,
    required this.label,
    required this.group,
  });

  factory PermissionDefinition.fromJson(Map<String, dynamic> j) => PermissionDefinition(
        key: j['key'] as String,
        label: j['label'] as String,
        group: (j['group'] ?? 'عام') as String,
      );
}

class DepartmentSettings {
  final String homeScreen;
  final bool viewAllAttendance;
  final bool approveOutsideAttendance;
  final bool viewMap;
  final bool viewTaskRoutes;
  final bool manageTasks;
  final bool viewEvaluations;
  final bool manageInternalRequests;
  final bool approveLeaves;
  final bool manageEmployees;
  final bool showLeaves;

  const DepartmentSettings({
    this.homeScreen = 'default',
    this.viewAllAttendance = false,
    this.approveOutsideAttendance = false,
    this.viewMap = false,
    this.viewTaskRoutes = false,
    this.manageTasks = false,
    this.viewEvaluations = false,
    this.manageInternalRequests = false,
    this.approveLeaves = false,
    this.manageEmployees = false,
    this.showLeaves = true,
  });

  factory DepartmentSettings.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const DepartmentSettings();
    return DepartmentSettings(
      homeScreen: (j['home_screen'] ?? 'default') as String,
      viewAllAttendance: j['view_all_attendance'] == true,
      approveOutsideAttendance: j['approve_outside_attendance'] == true,
      viewMap: j['view_map'] == true,
      viewTaskRoutes: j['view_task_routes'] == true,
      manageTasks: j['manage_tasks'] == true,
      viewEvaluations: j['view_evaluations'] == true,
      manageInternalRequests: j['manage_internal_requests'] == true,
      approveLeaves: j['approve_leaves'] == true,
      manageEmployees: j['manage_employees'] == true,
      showLeaves: j['show_leaves'] is bool ? j['show_leaves'] as bool : true,
    );
  }

  Map<String, dynamic> toMap() => {
        'home_screen': homeScreen,
        'view_all_attendance': viewAllAttendance,
        'approve_outside_attendance': approveOutsideAttendance,
        'view_map': viewMap,
        'view_task_routes': viewTaskRoutes,
        'manage_tasks': manageTasks,
        'view_evaluations': viewEvaluations,
        'manage_internal_requests': manageInternalRequests,
        'approve_leaves': approveLeaves,
        'manage_employees': manageEmployees,
        'show_leaves': showLeaves,
      };

  DepartmentSettings copyWith({
    String? homeScreen,
    bool? viewAllAttendance,
    bool? approveOutsideAttendance,
    bool? viewMap,
    bool? viewTaskRoutes,
    bool? manageTasks,
    bool? viewEvaluations,
    bool? manageInternalRequests,
    bool? approveLeaves,
    bool? manageEmployees,
    bool? showLeaves,
  }) =>
      DepartmentSettings(
        homeScreen: homeScreen ?? this.homeScreen,
        viewAllAttendance: viewAllAttendance ?? this.viewAllAttendance,
        approveOutsideAttendance: approveOutsideAttendance ?? this.approveOutsideAttendance,
        viewMap: viewMap ?? this.viewMap,
        viewTaskRoutes: viewTaskRoutes ?? this.viewTaskRoutes,
        manageTasks: manageTasks ?? this.manageTasks,
        viewEvaluations: viewEvaluations ?? this.viewEvaluations,
        manageInternalRequests: manageInternalRequests ?? this.manageInternalRequests,
        approveLeaves: approveLeaves ?? this.approveLeaves,
        manageEmployees: manageEmployees ?? this.manageEmployees,
        showLeaves: showLeaves ?? this.showLeaves,
      );
}

class Department {
  final int id;
  final String name;
  final String description;
  final int? managerId;
  final String? managerName;
  final int employeeCount;
  final int openTickets;
  final int incomingRequests;
  final DepartmentSettings settings;

  const Department({
    required this.id,
    required this.name,
    required this.description,
    this.managerId,
    this.managerName,
    this.employeeCount = 0,
    this.openTickets = 0,
    this.incomingRequests = 0,
    this.settings = const DepartmentSettings(),
  });

  factory Department.fromJson(Map<String, dynamic> j) => Department(
        id: j['id'] as int,
        name: (j['name'] ?? '') as String,
        description: (j['description'] ?? '') as String,
        managerId: j['manager_id'] as int?,
        managerName: j['manager_name'] as String?,
        employeeCount: (j['employee_count'] ?? 0) as int,
        openTickets: (j['open_tickets'] ?? 0) as int,
        incomingRequests: (j['incoming_requests'] ?? 0) as int,
        settings: DepartmentSettings.fromJson(j['settings'] as Map<String, dynamic>?),
      );
}

class Shift {
  final int id;
  final String name;
  final String startTime;
  final String endTime;

  const Shift({
    required this.id,
    required this.name,
    required this.startTime,
    required this.endTime,
  });

  factory Shift.fromJson(Map<String, dynamic> j) => Shift(
        id: j['id'] as int,
        name: (j['name'] ?? '') as String,
        startTime: (j['start_time'] ?? '') as String,
        endTime: (j['end_time'] ?? '') as String,
      );
}

class Employee {
  final int id;
  final String employeeCode;
  final String fullName;
  final String email;
  final String phone;
  final String role;
  final String jobTitle;
  final int? departmentId;
  final String? departmentName;
  final int? shiftId;
  final String? shiftName;
  final String? shiftStartTime;
  final String? shiftEndTime;
  final String status;
  final String avatarColor;
  final int activeTickets;
  final double? currentLat;
  final double? currentLng;
  final Map<String, bool> permissions;
  final String departmentHomeScreen;
  final DepartmentSettings departmentSettings;
  final bool isOwner;

  const Employee({
    required this.id,
    required this.employeeCode,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.role,
    required this.jobTitle,
    this.departmentId,
    this.departmentName,
    this.shiftId,
    this.shiftName,
    this.shiftStartTime,
    this.shiftEndTime,
    required this.status,
    required this.avatarColor,
    this.activeTickets = 0,
    this.currentLat,
    this.currentLng,
    this.permissions = const {},
    this.departmentHomeScreen = 'default',
    this.departmentSettings = const DepartmentSettings(),
    this.isOwner = false,
  });

  bool get isManager => role == 'admin' || role == 'supervisor';

  bool can(String permKey) {
    if (role == 'admin') return true;
    return permissions[permKey] ?? false;
  }

  Employee copyWith({
    Map<String, bool>? permissions,
    double? currentLat,
    double? currentLng,
    String? departmentHomeScreen,
    DepartmentSettings? departmentSettings,
    bool? isOwner,
  }) =>
      Employee(
        id: id,
        employeeCode: employeeCode,
        fullName: fullName,
        email: email,
        phone: phone,
        role: role,
        jobTitle: jobTitle,
        departmentId: departmentId,
        departmentName: departmentName,
        shiftId: shiftId,
        shiftName: shiftName,
        shiftStartTime: shiftStartTime,
        shiftEndTime: shiftEndTime,
        status: status,
        avatarColor: avatarColor,
        activeTickets: activeTickets,
        currentLat: currentLat ?? this.currentLat,
        currentLng: currentLng ?? this.currentLng,
        permissions: permissions ?? this.permissions,
        departmentHomeScreen: departmentHomeScreen ?? this.departmentHomeScreen,
        departmentSettings: departmentSettings ?? this.departmentSettings,
        isOwner: isOwner ?? this.isOwner,
      );

  factory Employee.fromJson(Map<String, dynamic> j) {
    final rawPerms = j['permissions'] as Map<String, dynamic>?;
    final perms = <String, bool>{};
    rawPerms?.forEach((k, v) {
      if (v is bool) perms[k] = v;
    });
    final deptSettings = DepartmentSettings.fromJson(j['department_settings'] as Map<String, dynamic>?);
    return Employee(
      id: j['id'] as int,
      employeeCode: (j['employee_code'] ?? '') as String,
      fullName: (j['full_name'] ?? '') as String,
      email: (j['email'] ?? '') as String,
      phone: (j['phone'] ?? '') as String,
      role: (j['role'] ?? 'agent') as String,
      jobTitle: (j['job_title'] ?? '') as String,
      departmentId: j['department_id'] as int?,
      departmentName: j['department_name'] as String?,
      shiftId: j['shift_id'] as int?,
      shiftName: j['shift_name'] as String?,
      shiftStartTime: j['shift_start_time'] as String?,
      shiftEndTime: j['shift_end_time'] as String?,
      status: (j['status'] ?? 'active') as String,
      avatarColor: (j['avatar_color'] ?? '#0F766E') as String,
      activeTickets: (j['active_tickets'] ?? 0) as int,
      currentLat: (j['current_lat'] as num?)?.toDouble(),
      currentLng: (j['current_lng'] as num?)?.toDouble(),
      permissions: perms,
      departmentHomeScreen: (j['department_home_screen'] ?? deptSettings.homeScreen) as String,
      departmentSettings: deptSettings,
      isOwner: j['is_owner'] == true || j['is_owner'] == 1,
    );
  }
}

class AssistantChipData {
  final int id;
  final String fullName;
  final String avatarColor;

  const AssistantChipData({required this.id, required this.fullName, required this.avatarColor});

  factory AssistantChipData.fromJson(Map<String, dynamic> j) => AssistantChipData(
        id: j['id'] as int,
        fullName: (j['full_name'] ?? '') as String,
        avatarColor: (j['avatar_color'] ?? '#0F766E') as String,
      );
}

class TransferEntry {
  final String from;
  final String to;
  final String by;
  final String reason;
  final String at;

  const TransferEntry({
    required this.from,
    required this.to,
    required this.by,
    required this.reason,
    required this.at,
  });

  factory TransferEntry.fromJson(Map<String, dynamic> j) => TransferEntry(
        from: (j['from'] ?? '') as String,
        to: (j['to'] ?? '') as String,
        by: (j['by'] ?? '') as String,
        reason: (j['reason'] ?? '') as String,
        at: (j['at'] ?? '') as String,
      );
}

class TaskReport {
  final int id;
  final int ticketId;
  final int? authorId;
  final String reportStage; // 'in_progress' | 'final'
  final String authorName;
  final String authorColor;
  final String summary;
  final String partsUsed;
  final String recommendations;
  final int durationMinutes;
  final String clientStatus;
  final String createdAt;

  const TaskReport({
    required this.id,
    required this.ticketId,
    this.authorId,
    this.reportStage = 'final',
    required this.authorName,
    required this.authorColor,
    required this.summary,
    required this.partsUsed,
    required this.recommendations,
    required this.durationMinutes,
    required this.clientStatus,
    required this.createdAt,
  });

  bool get isInProgress => reportStage == 'in_progress';

  factory TaskReport.fromJson(Map<String, dynamic> j) => TaskReport(
        id: j['id'] as int,
        ticketId: j['ticket_id'] as int,
        authorId: j['author_id'] as int?,
        reportStage: (j['report_stage'] ?? 'final') as String,
        authorName: (j['author_name'] ?? 'فني') as String,
        authorColor: (j['author_color'] ?? '#0F766E') as String,
        summary: (j['summary'] ?? '') as String,
        partsUsed: (j['parts_used'] ?? '') as String,
        recommendations: (j['recommendations'] ?? '') as String,
        durationMinutes: (j['duration_minutes'] ?? 0) as int,
        clientStatus: (j['client_status'] ?? 'مكتمل') as String,
        createdAt: (j['created_at'] ?? '') as String,
      );
}

class TaskLocationLog {
  final int id;
  final int ticketId;
  final int employeeId;
  final String employeeName;
  final String employeeColor;
  final String eventType;
  final double lat;
  final double lng;
  final double? accuracyMeters;
  final int? distanceToClientMeters;
  final String recordedAt;

  const TaskLocationLog({
    required this.id,
    required this.ticketId,
    required this.employeeId,
    required this.employeeName,
    required this.employeeColor,
    required this.eventType,
    required this.lat,
    required this.lng,
    this.accuracyMeters,
    this.distanceToClientMeters,
    required this.recordedAt,
  });

  factory TaskLocationLog.fromJson(Map<String, dynamic> j) => TaskLocationLog(
        id: (j['id'] ?? 0) as int,
        ticketId: (j['ticket_id'] ?? 0) as int,
        employeeId: (j['employee_id'] ?? 0) as int,
        employeeName: (j['employee_name'] ?? 'فني') as String,
        employeeColor: (j['employee_color'] ?? '#0F766E') as String,
        eventType: (j['event_type'] ?? 'arrived') as String,
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        accuracyMeters: (j['accuracy_meters'] as num?)?.toDouble(),
        distanceToClientMeters: j['distance_to_client_meters'] as int?,
        recordedAt: (j['recorded_at'] ?? '') as String,
      );
}

class RegistrationRequest {
  final int id;
  final String fullName;
  final String email;
  final String phone;
  final String jobTitle;
  final int? requestedDepartmentId;
  final String? requestedDepartmentName;
  final String note;
  final String status;
  final String? reviewerName;
  final String reviewNote;
  final String createdAt;

  const RegistrationRequest({
    required this.id,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.jobTitle,
    this.requestedDepartmentId,
    this.requestedDepartmentName,
    required this.note,
    required this.status,
    this.reviewerName,
    this.reviewNote = '',
    required this.createdAt,
  });

  factory RegistrationRequest.fromJson(Map<String, dynamic> j) => RegistrationRequest(
        id: (j['id'] ?? 0) as int,
        fullName: (j['full_name'] ?? '') as String,
        email: (j['email'] ?? '') as String,
        phone: (j['phone'] ?? '') as String,
        jobTitle: (j['job_title'] ?? '') as String,
        requestedDepartmentId: j['requested_department_id'] as int?,
        requestedDepartmentName: j['requested_department_name'] as String?,
        note: (j['note'] ?? '') as String,
        status: (j['status'] ?? 'pending') as String,
        reviewerName: j['reviewer_name'] as String?,
        reviewNote: (j['review_note'] ?? '') as String,
        createdAt: (j['created_at'] ?? '') as String,
      );
}

class TaskRejection {
  final int id;
  final String employeeName;
  final String reason;
  final String createdAt;
  final String ticketNumber;
  final String ticketTitle;

  const TaskRejection({
    required this.id,
    required this.employeeName,
    required this.reason,
    required this.createdAt,
    this.ticketNumber = '',
    this.ticketTitle = '',
  });

  factory TaskRejection.fromJson(Map<String, dynamic> j) => TaskRejection(
        id: (j['id'] ?? 0) as int,
        employeeName: (j['employee_name'] ?? '') as String,
        reason: (j['reason'] ?? '') as String,
        createdAt: (j['created_at'] ?? '') as String,
        ticketNumber: (j['ticket_number'] ?? '') as String,
        ticketTitle: (j['ticket_title'] ?? '') as String,
      );
}

class SubtaskCheckItem {
  final int id;
  final String text;
  final bool done;
  final String? doneAt;

  const SubtaskCheckItem({
    required this.id,
    required this.text,
    required this.done,
    this.doneAt,
  });

  factory SubtaskCheckItem.fromJson(Map<String, dynamic> j) => SubtaskCheckItem(
        id: (j['id'] ?? 0) as int,
        text: (j['text'] ?? '') as String,
        done: (j['done'] ?? false) as bool,
        doneAt: j['done_at'] as String?,
      );
}

class TaskSubtask {
  final int id;
  final int ticketId;
  final int? assigneeId;
  final String assigneeName;
  final String assigneeColor;
  final String title;
  final List<SubtaskCheckItem> items;
  final int doneCount;
  final int totalCount;

  const TaskSubtask({
    required this.id,
    required this.ticketId,
    this.assigneeId,
    required this.assigneeName,
    required this.assigneeColor,
    required this.title,
    required this.items,
    required this.doneCount,
    required this.totalCount,
  });

  bool get allDone => totalCount > 0 && doneCount == totalCount;

  factory TaskSubtask.fromJson(Map<String, dynamic> j) {
    final items = (j['items'] as List<dynamic>? ?? [])
        .map((e) => SubtaskCheckItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return TaskSubtask(
      id: (j['id'] ?? 0) as int,
      ticketId: (j['ticket_id'] ?? 0) as int,
      assigneeId: j['assignee_id'] as int?,
      assigneeName: (j['assignee_name'] ?? 'غير محدد') as String,
      assigneeColor: (j['assignee_color'] ?? '#0F766E') as String,
      title: (j['title'] ?? '') as String,
      items: items,
      doneCount: (j['done_count'] ?? items.where((i) => i.done).length) as int,
      totalCount: (j['total_count'] ?? items.length) as int,
    );
  }
}

class Ticket {
  final int id;
  final String ticketNumber;
  final String title;
  final String description;
  final String category;
  final String priority;
  final String status;
  final String fieldStatus;
  final String requesterName;
  final String requesterContact;
  final String clientAddress;
  final double? clientLat;
  final double? clientLng;
  final int? departmentId;
  final String? departmentName;
  final int? supervisorId;
  final String? supervisorName;
  final int? assigneeId;
  final String? assigneeName;
  final String? assigneeColor;
  final List<int> assistantIds;
  final List<AssistantChipData> assistants;
  final String rejectionReason;
  final List<TransferEntry> transferHistory;
  final String slaState;
  final String slaResponseDueAt;
  final String slaResolveDueAt;
  final int resolveMinutesRemaining;
  final int notesCount;
  final int reportsCount;
  final String createdAt;

  const Ticket({
    required this.id,
    required this.ticketNumber,
    required this.title,
    required this.description,
    required this.category,
    required this.priority,
    required this.status,
    this.fieldStatus = 'assigned',
    required this.requesterName,
    required this.requesterContact,
    this.clientAddress = '',
    this.clientLat,
    this.clientLng,
    this.departmentId,
    this.departmentName,
    this.supervisorId,
    this.supervisorName,
    this.assigneeId,
    this.assigneeName,
    this.assigneeColor,
    this.assistantIds = const [],
    this.assistants = const [],
    this.rejectionReason = '',
    this.transferHistory = const [],
    required this.slaState,
    required this.slaResponseDueAt,
    required this.slaResolveDueAt,
    required this.resolveMinutesRemaining,
    this.notesCount = 0,
    this.reportsCount = 0,
    required this.createdAt,
  });

  factory Ticket.fromJson(Map<String, dynamic> j) => Ticket(
        id: j['id'] as int,
        ticketNumber: (j['ticket_number'] ?? '') as String,
        title: (j['title'] ?? '') as String,
        description: (j['description'] ?? '') as String,
        category: (j['category'] ?? 'دعم تقني') as String,
        priority: (j['priority'] ?? 'medium') as String,
        status: (j['status'] ?? 'open') as String,
        fieldStatus: (j['field_status'] ?? 'assigned') as String,
        requesterName: (j['requester_name'] ?? '') as String,
        requesterContact: (j['requester_contact'] ?? '') as String,
        clientAddress: (j['client_address'] ?? '') as String,
        clientLat: (j['client_lat'] as num?)?.toDouble(),
        clientLng: (j['client_lng'] as num?)?.toDouble(),
        departmentId: j['department_id'] as int?,
        departmentName: j['department_name'] as String?,
        supervisorId: j['supervisor_id'] as int?,
        supervisorName: j['supervisor_name'] as String?,
        assigneeId: j['assignee_id'] as int?,
        assigneeName: j['assignee_name'] as String?,
        assigneeColor: j['assignee_color'] as String?,
        assistantIds: (j['assistant_ids'] as List<dynamic>? ?? []).map((e) => e as int).toList(),
        assistants: (j['assistants'] as List<dynamic>? ?? [])
            .map((e) => AssistantChipData.fromJson(e as Map<String, dynamic>))
            .toList(),
        rejectionReason: (j['rejection_reason'] ?? '') as String,
        transferHistory: (j['transfer_history'] as List<dynamic>? ?? [])
            .map((e) => TransferEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
        slaState: (j['sla_state'] ?? 'on_track') as String,
        slaResponseDueAt: (j['sla_response_due_at'] ?? '') as String,
        slaResolveDueAt: (j['sla_resolve_due_at'] ?? '') as String,
        resolveMinutesRemaining: (j['resolve_minutes_remaining'] ?? 0) as int,
        notesCount: (j['notes_count'] ?? 0) as int,
        reportsCount: (j['reports_count'] ?? 0) as int,
        createdAt: (j['created_at'] ?? '') as String,
      );
}

class TicketNote {
  final int id;
  final int ticketId;
  final String content;
  final bool isInternal;
  final String authorName;
  final String authorRole;
  final String authorColor;
  final String createdAt;

  const TicketNote({
    required this.id,
    required this.ticketId,
    required this.content,
    required this.isInternal,
    required this.authorName,
    required this.authorRole,
    required this.authorColor,
    required this.createdAt,
  });

  factory TicketNote.fromJson(Map<String, dynamic> j) => TicketNote(
        id: j['id'] as int,
        ticketId: j['ticket_id'] as int,
        content: (j['content'] ?? '') as String,
        isInternal: (j['is_internal'] ?? true) as bool,
        authorName: (j['author_name'] ?? 'موظف') as String,
        authorRole: (j['author_role'] ?? 'agent') as String,
        authorColor: (j['author_color'] ?? '#0F766E') as String,
        createdAt: (j['created_at'] ?? '') as String,
      );
}

class AttendanceRecord {
  final int id;
  final int employeeId;
  final String employeeName;
  final String jobTitle;
  final String avatarColor;
  final String workDate;
  final String? checkIn;
  final String? checkOut;
  final String status;
  final int workMinutes;
  final double? checkInLat;
  final double? checkInLng;
  final int? distanceMeters;
  final bool withinZone;
  final String zoneName;
  final String approvalStatus;
  final String outsideReason;
  final String reviewNote;
  final String notes;

  const AttendanceRecord({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.jobTitle,
    required this.avatarColor,
    required this.workDate,
    this.checkIn,
    this.checkOut,
    required this.status,
    required this.workMinutes,
    this.checkInLat,
    this.checkInLng,
    this.distanceMeters,
    this.withinZone = true,
    this.zoneName = '',
    this.approvalStatus = 'approved',
    this.outsideReason = '',
    this.reviewNote = '',
    required this.notes,
  });

  factory AttendanceRecord.fromJson(Map<String, dynamic> j) => AttendanceRecord(
        id: j['id'] as int,
        employeeId: j['employee_id'] as int,
        employeeName: (j['employee_name'] ?? '') as String,
        jobTitle: (j['job_title'] ?? '') as String,
        avatarColor: (j['avatar_color'] ?? '#0F766E') as String,
        workDate: (j['work_date'] ?? '') as String,
        checkIn: j['check_in'] as String?,
        checkOut: j['check_out'] as String?,
        status: (j['status'] ?? 'present') as String,
        workMinutes: (j['work_minutes'] ?? 0) as int,
        checkInLat: (j['check_in_lat'] as num?)?.toDouble(),
        checkInLng: (j['check_in_lng'] as num?)?.toDouble(),
        distanceMeters: j['distance_meters'] as int?,
        withinZone: j['within_zone'] == 1 || j['within_zone'] == true,
        zoneName: (j['zone_name'] ?? '') as String,
        approvalStatus: (j['approval_status'] ?? 'approved') as String,
        outsideReason: (j['outside_reason'] ?? '') as String,
        reviewNote: (j['review_note'] ?? '') as String,
        notes: (j['notes'] ?? '') as String,
      );
}

class LeaveRequest {
  final int id;
  final int employeeId;
  final String employeeName;
  final String departmentName;
  final String leaveType;
  final String startDate;
  final String endDate;
  final List<String> selectedDates;
  final String reason;
  final String status;
  final String? reviewerName;
  final String reviewNote;

  const LeaveRequest({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.departmentName,
    required this.leaveType,
    required this.startDate,
    required this.endDate,
    this.selectedDates = const [],
    required this.reason,
    required this.status,
    this.reviewerName,
    required this.reviewNote,
  });

  factory LeaveRequest.fromJson(Map<String, dynamic> j) {
    final sDate = (j['start_date'] ?? '') as String;
    final rawDates = (j['selected_dates'] as List<dynamic>?)
        ?.map((e) => e.toString())
        .where((s) => s.isNotEmpty)
        .toList();
    return LeaveRequest(
      id: j['id'] as int,
      employeeId: j['employee_id'] as int,
      employeeName: (j['employee_name'] ?? '') as String,
      departmentName: (j['department_name'] ?? '') as String,
      leaveType: (j['leave_type'] ?? 'annual') as String,
      startDate: sDate,
      endDate: (j['end_date'] ?? '') as String,
      selectedDates: (rawDates != null && rawDates.isNotEmpty)
          ? rawDates
          : (sDate.isNotEmpty ? [sDate] : const []),
      reason: (j['reason'] ?? '') as String,
      status: (j['status'] ?? 'pending') as String,
      reviewerName: j['reviewer_name'] as String?,
      reviewNote: (j['review_note'] ?? '') as String,
    );
  }
}

class InternalRequest {
  final int id;
  final String requestNumber;
  final String title;
  final String description;
  final String requestType;
  final String priority;
  final String status;
  final int? fromDepartmentId;
  final String fromDepartmentName;
  final int? toDepartmentId;
  final String toDepartmentName;
  final int? createdBy;
  final String creatorName;
  final int? assignedTo;
  final String assignedToName;
  final int? approvedBy;
  final String approvedByName;
  final String approvedAt;
  final String completedAt;
  final String rejectionReason;
  final int? parentRequestId;
  final List<TransferEntry> transferHistory;
  final String resolutionNote;
  final String createdAt;

  const InternalRequest({
    required this.id,
    required this.requestNumber,
    required this.title,
    required this.description,
    required this.requestType,
    required this.priority,
    required this.status,
    this.fromDepartmentId,
    required this.fromDepartmentName,
    this.toDepartmentId,
    required this.toDepartmentName,
    this.createdBy,
    required this.creatorName,
    this.assignedTo,
    this.assignedToName = '',
    this.approvedBy,
    this.approvedByName = '',
    this.approvedAt = '',
    this.completedAt = '',
    this.rejectionReason = '',
    this.parentRequestId,
    this.transferHistory = const [],
    this.resolutionNote = '',
    required this.createdAt,
  });

  factory InternalRequest.fromJson(Map<String, dynamic> j) => InternalRequest(
        id: j['id'] as int,
        requestNumber: (j['request_number'] ?? '') as String,
        title: (j['title'] ?? '') as String,
        description: (j['description'] ?? '') as String,
        requestType: (j['request_type'] ?? 'spare_part') as String,
        priority: (j['priority'] ?? 'medium') as String,
        status: (j['status'] ?? 'pending') as String,
        fromDepartmentId: j['from_department_id'] as int?,
        fromDepartmentName: (j['from_department_name'] ?? '') as String,
        toDepartmentId: j['to_department_id'] as int?,
        toDepartmentName: (j['to_department_name'] ?? '') as String,
        createdBy: j['created_by'] as int?,
        creatorName: (j['creator_name'] ?? '') as String,
        assignedTo: j['assigned_to'] as int?,
        assignedToName: (j['assigned_to_name'] ?? '') as String,
        approvedBy: j['approved_by'] as int?,
        approvedByName: (j['approved_by_name'] ?? '') as String,
        approvedAt: (j['approved_at'] ?? '') as String,
        completedAt: (j['completed_at'] ?? '') as String,
        rejectionReason: (j['rejection_reason'] ?? '') as String,
        parentRequestId: j['parent_request_id'] as int?,
        transferHistory: (j['transfer_history'] as List<dynamic>? ?? [])
            .map((e) => TransferEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
        resolutionNote: (j['resolution_note'] ?? '') as String,
        createdAt: (j['created_at'] ?? '') as String,
      );
}

class NearbyAlert {
  final int ticketId;
  final String ticketNumber;
  final String ticketTitle;
  final int technicianId;
  final String technicianName;
  final String availabilityStatus;
  final String availabilityLabel;
  final double distanceKm;
  final String priority;

  const NearbyAlert({
    required this.ticketId,
    required this.ticketNumber,
    required this.ticketTitle,
    required this.technicianId,
    required this.technicianName,
    this.availabilityStatus = 'available',
    this.availabilityLabel = 'متاح',
    required this.distanceKm,
    required this.priority,
  });

  factory NearbyAlert.fromJson(Map<String, dynamic> j) => NearbyAlert(
        ticketId: j['ticket_id'] as int,
        ticketNumber: (j['ticket_number'] ?? '') as String,
        ticketTitle: (j['ticket_title'] ?? '') as String,
        technicianId: j['technician_id'] as int,
        technicianName: (j['technician_name'] ?? '') as String,
        availabilityStatus: (j['availability_status'] ?? 'available') as String,
        availabilityLabel: (j['availability_label'] ?? 'متاح') as String,
        distanceKm: (j['distance_km'] as num).toDouble(),
        priority: (j['priority'] ?? 'medium') as String,
      );
}

class ClientBranch {
  final int id;
  final String name;
  final String address;
  final double? lat;
  final double? lng;

  const ClientBranch({
    required this.id,
    required this.name,
    this.address = '',
    this.lat,
    this.lng,
  });

  factory ClientBranch.fromJson(Map<String, dynamic> j) => ClientBranch(
        id: (j['id'] ?? 0) as int,
        name: (j['name'] ?? '') as String,
        address: (j['address'] ?? '') as String,
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
      );
}

class ClientContact {
  final int id;
  final String fullName;
  final String phone;
  final String roleLabel;
  final String? branchName;

  const ClientContact({
    required this.id,
    required this.fullName,
    this.phone = '',
    this.roleLabel = 'مسؤول فرع',
    this.branchName,
  });

  factory ClientContact.fromJson(Map<String, dynamic> j) => ClientContact(
        id: (j['id'] ?? 0) as int,
        fullName: (j['full_name'] ?? '') as String,
        phone: (j['phone'] ?? '') as String,
        roleLabel: (j['role_label'] ?? 'مسؤول فرع') as String,
        branchName: j['branch_name'] as String?,
      );
}

class MediaStats {
  final int retentionDays;
  final int warnDays;
  final int maxFileBytes;
  final int totalFiles;
  final int totalBytes;
  final int expiringSoonCount;
  final int expiringSoonBytes;
  final int expiredCount;
  final int cleanedCount;

  const MediaStats({
    this.retentionDays = 60,
    this.warnDays = 7,
    this.maxFileBytes = 512000,
    this.totalFiles = 0,
    this.totalBytes = 0,
    this.expiringSoonCount = 0,
    this.expiringSoonBytes = 0,
    this.expiredCount = 0,
    this.cleanedCount = 0,
  });

  factory MediaStats.fromJson(Map<String, dynamic> j) {
    final s = (j['settings'] as Map<String, dynamic>?) ?? {};
    return MediaStats(
      retentionDays: (s['retention_days'] ?? 60) as int,
      warnDays: (s['warn_days'] ?? 7) as int,
      maxFileBytes: (s['max_file_bytes'] ?? 512000) as int,
      totalFiles: (j['totalFiles'] ?? 0) as int,
      totalBytes: (j['totalBytes'] ?? 0) as int,
      expiringSoonCount: (j['expiringSoonCount'] ?? 0) as int,
      expiringSoonBytes: (j['expiringSoonBytes'] ?? 0) as int,
      expiredCount: (j['expiredCount'] ?? 0) as int,
      cleanedCount: (j['cleanedCount'] ?? 0) as int,
    );
  }
}

class TechnicianEvaluation {
  final int id;
  final String fullName;
  final String jobTitle;
  final String avatarColor;
  final String departmentName;
  final int completedCount;
  final int activeCount;
  final int rejectionCount;
  final int reportCount;
  final int score;
  final List<TaskRejection> rejections;

  const TechnicianEvaluation({
    required this.id,
    required this.fullName,
    required this.jobTitle,
    required this.avatarColor,
    required this.departmentName,
    required this.completedCount,
    required this.activeCount,
    required this.rejectionCount,
    required this.reportCount,
    required this.score,
    required this.rejections,
  });

  factory TechnicianEvaluation.fromJson(Map<String, dynamic> j) => TechnicianEvaluation(
        id: j['id'] as int,
        fullName: (j['full_name'] ?? '') as String,
        jobTitle: (j['job_title'] ?? '') as String,
        avatarColor: (j['avatar_color'] ?? '#0F766E') as String,
        departmentName: (j['department_name'] ?? '') as String,
        completedCount: (j['completed_count'] ?? 0) as int,
        activeCount: (j['active_count'] ?? 0) as int,
        rejectionCount: (j['rejection_count'] ?? 0) as int,
        reportCount: (j['report_count'] ?? 0) as int,
        score: (j['score'] ?? 0) as int,
        rejections: (j['rejections'] as List<dynamic>? ?? [])
            .map((e) => TaskRejection.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class AppNotification {
  final int id;
  final String title;
  final String body;
  final String kind;
  final int? referenceId;
  final bool isRead;
  final String createdAt;

  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.kind,
    this.referenceId,
    required this.isRead,
    required this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: j['id'] as int,
        title: (j['title'] ?? '') as String,
        body: (j['body'] ?? '') as String,
        kind: (j['kind'] ?? 'info') as String,
        referenceId: j['reference_id'] as int?,
        isRead: (j['is_read'] ?? false) as bool,
        createdAt: (j['created_at'] ?? '') as String,
      );
}

class TeamWorkloadItem {
  final int id;
  final String fullName;
  final String jobTitle;
  final String avatarColor;
  final int activeTickets;
  final int resolvedTickets;

  const TeamWorkloadItem({
    required this.id,
    required this.fullName,
    required this.jobTitle,
    required this.avatarColor,
    required this.activeTickets,
    required this.resolvedTickets,
  });

  factory TeamWorkloadItem.fromJson(Map<String, dynamic> j) => TeamWorkloadItem(
        id: j['id'] as int,
        fullName: (j['full_name'] ?? '') as String,
        jobTitle: (j['job_title'] ?? '') as String,
        avatarColor: (j['avatar_color'] ?? '#0F766E') as String,
        activeTickets: (j['active_tickets'] ?? 0) as int,
        resolvedTickets: (j['resolved_tickets'] ?? 0) as int,
      );
}

class DashboardData {
  final int totalEmployees;
  final int presentToday;
  final int lateToday;
  final int pendingLeaves;
  final int totalTickets;
  final int openCount;
  final int inProgressCount;
  final int waitingCount;
  final int resolvedCount;
  final int criticalOpen;
  final int unassignedCount;
  final int slaComplianceRate;
  final int avgResponseMinutes;
  final int avgResolveMinutes;
  final int unreadNotifications;
  final List<TeamWorkloadItem> teamWorkload;
  final List<Map<String, dynamic>> urgentTickets;

  const DashboardData({
    required this.totalEmployees,
    required this.presentToday,
    required this.lateToday,
    required this.pendingLeaves,
    required this.totalTickets,
    required this.openCount,
    required this.inProgressCount,
    required this.waitingCount,
    required this.resolvedCount,
    required this.criticalOpen,
    required this.unassignedCount,
    required this.slaComplianceRate,
    required this.avgResponseMinutes,
    required this.avgResolveMinutes,
    required this.unreadNotifications,
    required this.teamWorkload,
    required this.urgentTickets,
  });

  factory DashboardData.fromJson(Map<String, dynamic> j) {
    final k = (j['kpis'] ?? {}) as Map<String, dynamic>;
    final wl = (j['teamWorkload'] ?? []) as List<dynamic>;
    final ut = (j['urgentTickets'] ?? []) as List<dynamic>;
    return DashboardData(
      totalEmployees: (k['totalEmployees'] ?? 0) as int,
      presentToday: (k['presentToday'] ?? 0) as int,
      lateToday: (k['lateToday'] ?? 0) as int,
      pendingLeaves: (k['pendingLeaves'] ?? 0) as int,
      totalTickets: (k['totalTickets'] ?? 0) as int,
      openCount: (k['openCount'] ?? 0) as int,
      inProgressCount: (k['inProgressCount'] ?? 0) as int,
      waitingCount: (k['waitingCount'] ?? 0) as int,
      resolvedCount: (k['resolvedCount'] ?? 0) as int,
      criticalOpen: (k['criticalOpen'] ?? 0) as int,
      unassignedCount: (k['unassignedCount'] ?? 0) as int,
      slaComplianceRate: (k['slaComplianceRate'] ?? 100) as int,
      avgResponseMinutes: (k['avgResponseMinutes'] ?? 0) as int,
      avgResolveMinutes: (k['avgResolveMinutes'] ?? 0) as int,
      unreadNotifications: (k['unreadNotifications'] ?? 0) as int,
      teamWorkload: wl.map((e) => TeamWorkloadItem.fromJson(e as Map<String, dynamic>)).toList(),
      urgentTickets: ut.map((e) => e as Map<String, dynamic>).toList(),
    );
  }
}

class UiSettings {
  static const Map<String, bool> defaults = {
    'show_dashboard_sla_header': true,
    'show_dashboard_kpis': true,
    'show_dashboard_sla_bar': true,
    'show_dashboard_urgent_tickets': true,
    'show_dashboard_workload': true,
    'manager_show_map': true,
    'manager_show_attendance': true,
    'manager_show_departments': true,
    'manager_show_requests': true,
    'manager_show_evaluations': true,
    'manager_show_employees': true,
    'tech_show_tasks': true,
    'tech_show_attendance': true,
    'tech_show_attendance_history': true,
    'tech_show_leaves': true,
    'tech_show_requests': false,
    'enforce_gps': true,
  };

  final Map<String, bool> values;

  const UiSettings([this.values = defaults]);

  bool isEnabled(String key) => values[key] ?? defaults[key] ?? true;

  bool get showDashboardSlaHeader => isEnabled('show_dashboard_sla_header');
  bool get showDashboardKpis => isEnabled('show_dashboard_kpis');
  bool get showDashboardSlaBar => isEnabled('show_dashboard_sla_bar');
  bool get showDashboardUrgentTickets => isEnabled('show_dashboard_urgent_tickets');
  bool get showDashboardWorkload => isEnabled('show_dashboard_workload');

  bool get managerShowMap => isEnabled('manager_show_map');
  bool get managerShowAttendance => isEnabled('manager_show_attendance');
  bool get managerShowDepartments => isEnabled('manager_show_departments');
  bool get managerShowRequests => isEnabled('manager_show_requests');
  bool get managerShowEvaluations => isEnabled('manager_show_evaluations');
  bool get managerShowEmployees => isEnabled('manager_show_employees');

  bool get techShowTasks => isEnabled('tech_show_tasks');
  bool get techShowAttendance => isEnabled('tech_show_attendance');
  bool get techShowAttendanceHistory => isEnabled('tech_show_attendance_history');
  bool get techShowLeaves => isEnabled('tech_show_leaves');
  bool get techShowRequests => isEnabled('tech_show_requests');

  bool get enforceGps => isEnabled('enforce_gps');

  Map<String, bool> toMap() => Map<String, bool>.from(defaults)..addAll(values);

  factory UiSettings.fromJson(Map<String, dynamic> j) {
    final map = Map<String, bool>.from(defaults);
    for (final k in defaults.keys) {
      if (j[k] is bool) map[k] = j[k] as bool;
    }
    return UiSettings(map);
  }
}

class LiveOfficeMember {
  final int employeeId;
  final String fullName;
  final String jobTitle;
  final String departmentName;
  final String avatarColor;
  final String? checkInAt;
  final String status;
  final bool withinZone;
  final String approvalStatus;
  final String zoneName;
  final int? distanceMeters;
  final bool returnedFromField;

  const LiveOfficeMember({
    required this.employeeId,
    required this.fullName,
    required this.jobTitle,
    required this.departmentName,
    required this.avatarColor,
    this.checkInAt,
    required this.status,
    required this.withinZone,
    required this.approvalStatus,
    required this.zoneName,
    this.distanceMeters,
    this.returnedFromField = false,
  });

  factory LiveOfficeMember.fromJson(Map<String, dynamic> j) => LiveOfficeMember(
        employeeId: (j['employee_id'] as num?)?.toInt() ?? 0,
        fullName: (j['full_name'] as String?) ?? '',
        jobTitle: (j['job_title'] as String?) ?? '',
        departmentName: (j['department_name'] as String?) ?? '',
        avatarColor: (j['avatar_color'] as String?) ?? '#047857',
        checkInAt: j['check_in_at'] as String?,
        status: (j['status'] as String?) ?? 'present',
        withinZone: j['within_zone'] == true || j['within_zone'] == 1,
        approvalStatus: (j['approval_status'] as String?) ?? 'approved',
        zoneName: (j['zone_name'] as String?) ?? '',
        distanceMeters: (j['distance_meters'] as num?)?.toInt(),
        returnedFromField: j['returned_from_field'] == true,
      );
}

class LiveTaskMember {
  final int employeeId;
  final String fullName;
  final String jobTitle;
  final String departmentName;
  final String avatarColor;
  final int ticketId;
  final String ticketNumber;
  final String title;
  final String clientName;
  final String clientAddress;
  final String fieldStatus;
  final String priority;
  final String? startedTripAt;
  final String? arrivedAt;
  final String? workStartedAt;
  final int elapsedMinutes;

  const LiveTaskMember({
    required this.employeeId,
    required this.fullName,
    required this.jobTitle,
    required this.departmentName,
    required this.avatarColor,
    required this.ticketId,
    required this.ticketNumber,
    required this.title,
    required this.clientName,
    required this.clientAddress,
    required this.fieldStatus,
    required this.priority,
    this.startedTripAt,
    this.arrivedAt,
    this.workStartedAt,
    required this.elapsedMinutes,
  });

  factory LiveTaskMember.fromJson(Map<String, dynamic> j) => LiveTaskMember(
        employeeId: (j['employee_id'] as num?)?.toInt() ?? 0,
        fullName: (j['full_name'] as String?) ?? '',
        jobTitle: (j['job_title'] as String?) ?? '',
        departmentName: (j['department_name'] as String?) ?? '',
        avatarColor: (j['avatar_color'] as String?) ?? '#0F766E',
        ticketId: (j['ticket_id'] as num?)?.toInt() ?? 0,
        ticketNumber: (j['ticket_number'] as String?) ?? '',
        title: (j['title'] as String?) ?? '',
        clientName: (j['client_name'] as String?) ?? '',
        clientAddress: (j['client_address'] as String?) ?? '',
        fieldStatus: (j['field_status'] as String?) ?? 'started_trip',
        priority: (j['priority'] as String?) ?? 'medium',
        startedTripAt: j['started_trip_at'] as String?,
        arrivedAt: j['arrived_at'] as String?,
        workStartedAt: j['work_started_at'] as String?,
        elapsedMinutes: (j['elapsed_minutes'] as num?)?.toInt() ?? 0,
      );
}

class LiveReturningMember {
  final int employeeId;
  final String fullName;
  final String jobTitle;
  final String departmentName;
  final String avatarColor;
  final int ticketId;
  final String ticketNumber;
  final String title;
  final String clientName;
  final String fieldStatus;
  final String? departedAt;
  final String? returningStartedAt;
  final double? distanceKm;
  final int? etaMinutes;
  final String etaSource;
  final String? lastLocationAt;
  final double? currentLat;
  final double? currentLng;

  const LiveReturningMember({
    required this.employeeId,
    required this.fullName,
    required this.jobTitle,
    required this.departmentName,
    required this.avatarColor,
    required this.ticketId,
    required this.ticketNumber,
    required this.title,
    required this.clientName,
    required this.fieldStatus,
    this.departedAt,
    this.returningStartedAt,
    this.distanceKm,
    this.etaMinutes,
    required this.etaSource,
    this.lastLocationAt,
    this.currentLat,
    this.currentLng,
  });

  factory LiveReturningMember.fromJson(Map<String, dynamic> j) => LiveReturningMember(
        employeeId: (j['employee_id'] as num?)?.toInt() ?? 0,
        fullName: (j['full_name'] as String?) ?? '',
        jobTitle: (j['job_title'] as String?) ?? '',
        departmentName: (j['department_name'] as String?) ?? '',
        avatarColor: (j['avatar_color'] as String?) ?? '#B45309',
        ticketId: (j['ticket_id'] as num?)?.toInt() ?? 0,
        ticketNumber: (j['ticket_number'] as String?) ?? '',
        title: (j['title'] as String?) ?? '',
        clientName: (j['client_name'] as String?) ?? '',
        fieldStatus: (j['field_status'] as String?) ?? 'departed',
        departedAt: j['departed_at'] as String?,
        returningStartedAt: j['returning_started_at'] as String?,
        distanceKm: (j['distance_km'] as num?)?.toDouble(),
        etaMinutes: (j['eta_minutes'] as num?)?.toInt(),
        etaSource: (j['eta_source'] as String?) ?? 'unknown',
        lastLocationAt: j['last_location_at'] as String?,
        currentLat: (j['current_lat'] as num?)?.toDouble(),
        currentLng: (j['current_lng'] as num?)?.toDouble(),
      );
}

class LivePresenceData {
  final int inOfficeCount;
  final int onTaskCount;
  final int returningCount;
  final int? nearestEtaMinutes;
  final int avgSpeedKmh;
  final bool hasGeofence;
  final String geofenceName;
  final List<LiveOfficeMember> inOffice;
  final List<LiveTaskMember> onTask;
  final List<LiveReturningMember> returning;

  const LivePresenceData({
    required this.inOfficeCount,
    required this.onTaskCount,
    required this.returningCount,
    this.nearestEtaMinutes,
    required this.avgSpeedKmh,
    required this.hasGeofence,
    required this.geofenceName,
    required this.inOffice,
    required this.onTask,
    required this.returning,
  });

  factory LivePresenceData.fromJson(Map<String, dynamic> j) {
    final s = (j['summary'] as Map<String, dynamic>?) ?? {};
    final officeList = (j['in_office'] as List<dynamic>? ?? [])
        .map((e) => LiveOfficeMember.fromJson(e as Map<String, dynamic>))
        .toList();
    final taskList = (j['on_task'] as List<dynamic>? ?? [])
        .map((e) => LiveTaskMember.fromJson(e as Map<String, dynamic>))
        .toList();
    final retList = (j['returning'] as List<dynamic>? ?? [])
        .map((e) => LiveReturningMember.fromJson(e as Map<String, dynamic>))
        .toList();
    return LivePresenceData(
      inOfficeCount: (s['in_office_count'] as num?)?.toInt() ?? officeList.length,
      onTaskCount: (s['on_task_count'] as num?)?.toInt() ?? taskList.length,
      returningCount: (s['returning_count'] as num?)?.toInt() ?? retList.length,
      nearestEtaMinutes: (s['nearest_eta_minutes'] as num?)?.toInt(),
      avgSpeedKmh: (s['avg_speed_kmh'] as num?)?.toInt() ?? 35,
      hasGeofence: s['has_geofence'] == true,
      geofenceName: (s['geofence_name'] as String?) ?? '',
      inOffice: officeList,
      onTask: taskList,
      returning: retList,
    );
  }
}
