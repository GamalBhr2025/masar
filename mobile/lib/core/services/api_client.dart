import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/models.dart';
import 'demo_backend.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, [this.statusCode]);

  @override
  String toString() => message;
}

class MasarApiClient {
  MasarApiClient({
    String? baseUrl,
    http.Client? httpClient,
  })  : baseUrl = (baseUrl ?? const String.fromEnvironment('API_URL', defaultValue: 'https://3b.albazsolutions.com'))
            .replaceAll(RegExp(r'/$'), ''),
        _client = httpClient ?? http.Client();

  String baseUrl;
  String? _token;
  MasarDemoBackend? _demo;
  final http.Client _client;

  bool get isDemoMode => _demo != null;

  Employee startDemoMode(String email) {
    _demo ??= MasarDemoBackend();
    _token = 'demo-token';
    return _demo!.loginByEmail(email);
  }

  void setBaseUrl(String url) {
    baseUrl = url.trim().replaceAll(RegExp(r'/$'), '');
  }

  void setToken(String? token) {
    _token = token;
    if (token == null) _demo = null;
  }

  static const String _appKey = String.fromEnvironment('APP_KEY', defaultValue: '');

  Map<String, String> get _headers => {
        'Content-Type': 'application/json; charset=utf-8',
        if (_appKey.isNotEmpty) 'X-Masar-App-Key': _appKey,
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(
      queryParameters: query?.isEmpty ?? true ? null : query,
    );

    late http.Response res;
    try {
      switch (method) {
        case 'GET':
          res = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 10));
        case 'POST':
          res = await _client
              .post(uri, headers: _headers, body: jsonEncode(body ?? {}))
              .timeout(const Duration(seconds: 10));
        case 'PUT':
          res = await _client
              .put(uri, headers: _headers, body: jsonEncode(body ?? {}))
              .timeout(const Duration(seconds: 10));
        case 'PATCH':
          res = await _client
              .patch(uri, headers: _headers, body: jsonEncode(body ?? {}))
              .timeout(const Duration(seconds: 10));
        case 'DELETE':
          res = await _client.delete(uri, headers: _headers).timeout(const Duration(seconds: 10));
        default:
          throw ApiException('طريقة طلب غير مدعومة');
      }
    } on ApiException {
      rethrow;
    } catch (_) {
      const allowDemo = bool.fromEnvironment('ALLOW_DEMO', defaultValue: true);
      throw ApiException(
        allowDemo
            ? 'تعذر الاتصال بالخادم ($baseUrl). يمكنك تفعيل الوضع التجريبي المحلي أو ضبط رابط الخادم.'
            : 'تعذر الاتصال بالخادم ($baseUrl). يرجى التأكد من اتصال الإنترنت أو ضبط رابط الخادم.',
      );
    }

    Map<String, dynamic> data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      data = {};
    }

    if (res.statusCode >= 400) {
      throw ApiException((data['error'] as String?) ?? 'حدث خطأ غير متوقع (${res.statusCode})', res.statusCode);
    }
    return data;
  }

  Future<(String, Employee)> login(String email, String password) async {
    _demo = null;
    final data = await _request('POST', '/api/auth/login', body: {'email': email, 'password': password});
    final token = data['token'] as String;
    _token = token;
    return (token, Employee.fromJson(data['user'] as Map<String, dynamic>));
  }

  Future<List<Map<String, dynamic>>> getPublicDepartments() async {
    if (_demo != null) {
      return _demo!.getDepartments().map((d) => {'id': d.id, 'name': d.name}).toList();
    }
    try {
      final data = await _request('GET', '/api/auth/departments-public');
      return (data['departments'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [
        {'id': 1, 'name': 'الدعم الفني والصيانة'},
        {'id': 2, 'name': 'الشبكات والبنية التحتية'},
        {'id': 3, 'name': 'المشتريات والمخازن'},
        {'id': 4, 'name': 'الإدارة والتشغيل'},
        {'id': 5, 'name': 'المحاسبة والمالية'},
      ];
    }
  }

  Future<String> submitRegistrationRequest(Map<String, dynamic> payload) async {
    if (_demo != null) return _demo!.submitRegistrationRequest(payload);
    final data = await _request('POST', '/api/auth/register-request', body: payload);
    return (data['message'] as String?) ?? 'تم إرسال طلب التسجيل بنجاح وهو بانتظار موافقة مدير النظام.';
  }

  Future<List<RegistrationRequest>> getRegistrationRequests() async {
    if (_demo != null) return _demo!.getRegistrationRequests();
    final data = await _request('GET', '/api/registration-requests');
    return (data['requests'] as List<dynamic>? ?? [])
        .map((e) => RegistrationRequest.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<String> reviewRegistrationRequest(
    int id, {
    required String decision,
    String role = 'agent',
    int? departmentId,
    int? shiftId,
    Map<String, bool>? permissions,
    String reviewNote = '',
  }) async {
    if (_demo != null) {
      return _demo!.reviewRegistrationRequest(
        id,
        decision: decision,
        role: role,
        departmentId: departmentId,
        shiftId: shiftId,
        permissions: permissions,
        reviewNote: reviewNote,
      );
    }
    final data = await _request('POST', '/api/registration-requests/$id/review', body: {
      'decision': decision,
      'role': role,
      'department_id': departmentId,
      'shift_id': shiftId,
      'permissions': permissions,
      'review_note': reviewNote,
    });
    return (data['message'] as String?) ?? 'تمت معالجة الطلب';
  }

  Future<DashboardData> getDashboard() async {
    if (_demo != null) return _demo!.getDashboard();
    final data = await _request('GET', '/api/dashboard');
    return DashboardData.fromJson(data);
  }

  Future<LivePresenceData> getLivePresence() async {
    if (_demo != null) return _demo!.getLivePresence();
    final data = await _request('GET', '/api/dashboard/live-presence');
    return LivePresenceData.fromJson(data);
  }

  Future<GeofenceZone?> getGeofence() async {
    if (_demo != null) return _demo!.getGeofence();
    final data = await _request('GET', '/api/geofence');
    final z = data['zone'];
    return z == null ? null : GeofenceZone.fromJson(z as Map<String, dynamic>);
  }

  Future<GeofenceZone> saveGeofence({
    required String name,
    required String address,
    required double lat,
    required double lng,
    required int radiusMeters,
  }) async {
    if (_demo != null) {
      return _demo!.saveGeofence(name: name, address: address, lat: lat, lng: lng, radiusMeters: radiusMeters);
    }
    final data = await _request('PUT', '/api/geofence', body: {
      'name': name,
      'address': address,
      'lat': lat,
      'lng': lng,
      'radius_meters': radiusMeters,
    });
    return GeofenceZone.fromJson(data['zone'] as Map<String, dynamic>);
  }

  Future<List<PermissionDefinition>> getPermissionDefinitions() async {
    if (_demo != null) return _demo!.getPermissionDefs();
    final data = await _request('GET', '/api/permissions/definitions');
    return (data['permissions'] as List<dynamic>)
        .map((e) => PermissionDefinition.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Employee> updateEmployeePermissions(int employeeId, Map<String, bool> permissions) async {
    if (_demo != null) return _demo!.updatePermissions(employeeId, permissions);
    final data = await _request('PUT', '/api/employees/$employeeId/permissions', body: {'permissions': permissions});
    return Employee.fromJson(data['employee'] as Map<String, dynamic>);
  }

  Future<UiSettings> getUiSettings() async {
    if (_demo != null) return _demo!.getUiSettings();
    final data = await _request('GET', '/api/settings/ui');
    return UiSettings.fromJson((data['settings'] as Map<String, dynamic>?) ?? {});
  }

  Future<UiSettings> saveUiSettings(Map<String, bool> settings) async {
    if (_demo != null) return _demo!.saveUiSettings(settings);
    final data = await _request('PUT', '/api/settings/ui', body: {'settings': settings});
    return UiSettings.fromJson((data['settings'] as Map<String, dynamic>?) ?? {});
  }

  Future<Map<String, dynamic>> getLicenseStatus() async {
    if (_demo != null) {
      return {
        'server_id': 'MSR-DEMO-2026',
        'configured': true,
        'valid': true,
        'expired': false,
        'read_only': false,
        'company_name': 'مسار (وضع التجربة)',
        'plan': 'trial',
        'expires_at': DateTime.now().add(const Duration(days: 14)).toIso8601String(),
        'days_remaining': 14,
        'max_users': 50,
        'active_users': 5,
        'reason': 'وضع تجريبي محلي',
      };
    }
    final data = await _request('GET', '/api/license/status');
    return Map<String, dynamic>.from((data['license'] as Map?) ?? {});
  }

  Future<Map<String, dynamic>> activateLicense(String licenseKey) async {
    if (_demo != null) {
      return {
        'license': {
          'server_id': 'MSR-DEMO-2026',
          'configured': true,
          'valid': true,
          'expired': false,
          'read_only': false,
          'company_name': 'مسار (مفعّل تجريبياً)',
          'plan': 'yearly',
          'expires_at': DateTime.now().add(const Duration(days: 365)).toIso8601String(),
          'days_remaining': 365,
          'max_users': 50,
          'active_users': 5,
        },
        'message': 'تم تفعيل الرخصة في الوضع التجريبي',
      };
    }
    return _request('POST', '/api/license/activate', body: {'license_key': licenseKey});
  }

  Future<void> updateEmployeeLocation(int employeeId, double lat, double lng) async {
    if (_demo != null) {
      _demo!.updateEmployeeLocation(employeeId, lat, lng);
      return;
    }
    await _request('PATCH', '/api/employees/$employeeId/location', body: {'lat': lat, 'lng': lng});
  }

  Future<List<Department>> getDepartments() async {
    if (_demo != null) return _demo!.getDepartments();
    final data = await _request('GET', '/api/departments');
    return (data['departments'] as List<dynamic>)
        .map((e) => Department.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Department> createDepartment({required String name, String description = '', int? managerId}) async {
    if (_demo != null) return _demo!.createDepartment(name: name, description: description, managerId: managerId);
    final data = await _request('POST', '/api/departments', body: {
      'name': name,
      'description': description,
      'manager_id': managerId,
    });
    return Department.fromJson(data['department'] as Map<String, dynamic>);
  }

  Future<Department> updateDepartmentManager(int deptId, int? managerId) async {
    if (_demo != null) return _demo!.updateDepartmentManager(deptId, managerId);
    final data = await _request('PATCH', '/api/departments/$deptId', body: {'manager_id': managerId});
    return Department.fromJson(data['department'] as Map<String, dynamic>);
  }

  Future<Department> saveDepartmentSettings(int deptId, DepartmentSettings settings) async {
    if (_demo != null) return _demo!.saveDepartmentSettings(deptId, settings);
    final data = await _request('PUT', '/api/departments/$deptId/settings', body: {'settings': settings.toMap()});
    return Department.fromJson(data['department'] as Map<String, dynamic>);
  }

  Future<List<Shift>> getShifts() async {
    if (_demo != null) return _demo!.getShifts();
    final data = await _request('GET', '/api/shifts');
    return (data['shifts'] as List<dynamic>)
        .map((e) => Shift.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<Employee>> getEmployees({int? departmentId, String? search}) async {
    if (_demo != null) return _demo!.getEmployees(departmentId: departmentId, search: search);
    final query = <String, String>{};
    if (departmentId != null) query['department_id'] = '$departmentId';
    if (search != null && search.trim().isNotEmpty) query['search'] = search.trim();
    final data = await _request('GET', '/api/employees', query: query);
    return (data['employees'] as List<dynamic>)
        .map((e) => Employee.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Employee> createEmployee(Map<String, dynamic> payload) async {
    if (_demo != null) return _demo!.createEmployee(payload);
    final data = await _request('POST', '/api/employees', body: payload);
    return Employee.fromJson(data['employee'] as Map<String, dynamic>);
  }

  Future<Employee> updateEmployee(int id, Map<String, dynamic> payload) async {
    if (_demo != null) return _demo!.updateEmployee(id, payload);
    final data = await _request('PATCH', '/api/employees/$id', body: payload);
    return Employee.fromJson(data['employee'] as Map<String, dynamic>);
  }

  Future<List<AttendanceRecord>> getEmployeeAttendance(int employeeId) async {
    if (_demo != null) return _demo!.getEmployeeAttendance(employeeId);
    final data = await _request('GET', '/api/employees/$employeeId/attendance');
    return (data['records'] as List<dynamic>? ?? [])
        .map((e) => AttendanceRecord.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<Ticket>> getTickets({String? status, String? search, bool mine = false}) async {
    if (_demo != null) return _demo!.getTickets(status: status, search: search, mine: mine);
    final query = <String, String>{};
    if (status != null && status.isNotEmpty) query['status'] = status;
    if (search != null && search.trim().isNotEmpty) query['search'] = search.trim();
    if (mine) query['mine'] = 'true';
    final data = await _request('GET', '/api/tickets', query: query);
    return (data['tickets'] as List<dynamic>)
        .map((e) => Ticket.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<(Ticket, List<TicketNote>, List<TaskReport>, List<TaskRejection>, List<TaskSubtask>)> getTicketDetail(int id) async {
    if (_demo != null) return _demo!.getTicketDetail(id);
    final data = await _request('GET', '/api/tickets/$id');
    return (
      Ticket.fromJson(data['ticket'] as Map<String, dynamic>),
      (data['notes'] as List<dynamic>).map((e) => TicketNote.fromJson(e as Map<String, dynamic>)).toList(),
      (data['reports'] as List<dynamic>? ?? []).map((e) => TaskReport.fromJson(e as Map<String, dynamic>)).toList(),
      (data['rejections'] as List<dynamic>? ?? []).map((e) => TaskRejection.fromJson(e as Map<String, dynamic>)).toList(),
      (data['subtasks'] as List<dynamic>? ?? []).map((e) => TaskSubtask.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }

  Future<TaskSubtask> createSubtask(int ticketId, {required String title, int? assigneeId, List<String> items = const []}) async {
    if (_demo != null) return _demo!.createSubtask(ticketId, title: title, assigneeId: assigneeId, items: items);
    final data = await _request('POST', '/api/tickets/$ticketId/subtasks', body: {
      'title': title,
      'assignee_id': assigneeId,
      'items': items,
    });
    return TaskSubtask.fromJson(data['subtask'] as Map<String, dynamic>);
  }

  Future<TaskSubtask> updateSubtask(
    int ticketId,
    int subtaskId, {
    int? toggleItemId,
    bool? done,
    bool? selectAll,
    String? addItem,
    String? title,
    int? assigneeId,
  }) async {
    if (_demo != null) {
      return _demo!.updateSubtask(
        ticketId,
        subtaskId,
        toggleItemId: toggleItemId,
        done: done,
        selectAll: selectAll,
        addItem: addItem,
        title: title,
        assigneeId: assigneeId,
      );
    }
    final payload = <String, dynamic>{};
    if (toggleItemId != null) payload['toggle_item_id'] = toggleItemId;
    if (done != null) payload['done'] = done;
    if (selectAll != null) payload['select_all'] = selectAll;
    if (addItem != null) payload['add_item'] = addItem;
    if (title != null) payload['title'] = title;
    if (assigneeId != null) payload['assignee_id'] = assigneeId;
    final data = await _request('PATCH', '/api/tickets/$ticketId/subtasks/$subtaskId', body: payload);
    return TaskSubtask.fromJson(data['subtask'] as Map<String, dynamic>);
  }

  Future<void> deleteSubtask(int ticketId, int subtaskId) async {
    if (_demo != null) {
      _demo!.deleteSubtask(ticketId, subtaskId);
      return;
    }
    await _request('DELETE', '/api/tickets/$ticketId/subtasks/$subtaskId');
  }

  Future<Ticket> createTicket(Map<String, dynamic> payload) async {
    if (_demo != null) return _demo!.createTicket(payload);
    final data = await _request('POST', '/api/tickets', body: payload);
    return Ticket.fromJson(data['ticket'] as Map<String, dynamic>);
  }

  Future<Ticket> updateTicket(int id, Map<String, dynamic> payload) async {
    if (_demo != null) return _demo!.updateTicket(id, payload);
    final data = await _request('PATCH', '/api/tickets/$id', body: payload);
    return Ticket.fromJson(data['ticket'] as Map<String, dynamic>);
  }

  Future<Ticket> updateFieldStatus(
    int id,
    String fieldStatus, {
    String rejectionReason = '',
    double? lat,
    double? lng,
    double? accuracyMeters,
    int? returnEtaMinutes,
  }) async {
    if (_demo != null) {
      return _demo!.updateFieldStatus(
        id,
        fieldStatus,
        rejectionReason: rejectionReason,
        lat: lat,
        lng: lng,
        accuracyMeters: accuracyMeters,
        returnEtaMinutes: returnEtaMinutes,
      );
    }
    final body = <String, dynamic>{
      'field_status': fieldStatus,
      'rejection_reason': rejectionReason,
    };
    if (lat != null && lng != null) {
      body['lat'] = lat;
      body['lng'] = lng;
      if (accuracyMeters != null) body['accuracy_meters'] = accuracyMeters;
    }
    if (returnEtaMinutes != null && returnEtaMinutes > 0) {
      body['return_eta_minutes'] = returnEtaMinutes;
    }
    final data = await _request('POST', '/api/tickets/$id/field-status', body: body);
    return Ticket.fromJson(data['ticket'] as Map<String, dynamic>);
  }

  Future<List<TaskLocationLog>> getTaskLocationLogs(int ticketId) async {
    if (_demo != null) return _demo!.getTaskLocationLogs(ticketId);
    final data = await _request('GET', '/api/tickets/$ticketId/location-logs');
    return (data['logs'] as List<dynamic>? ?? [])
        .map((e) => TaskLocationLog.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Ticket> transferTicket(int id, int toEmployeeId, {String reason = ''}) async {
    if (_demo != null) return _demo!.transferTicket(id, toEmployeeId, reason);
    final data = await _request('POST', '/api/tickets/$id/transfer', body: {
      'to_employee_id': toEmployeeId,
      'reason': reason,
    });
    return Ticket.fromJson(data['ticket'] as Map<String, dynamic>);
  }

  Future<Ticket> updateAssistants(int id, List<int> assistantIds) async {
    if (_demo != null) return _demo!.updateAssistants(id, assistantIds);
    final data = await _request('PUT', '/api/tickets/$id/assistants', body: {'assistant_ids': assistantIds});
    return Ticket.fromJson(data['ticket'] as Map<String, dynamic>);
  }

  Future<TaskReport> addTaskReport(int ticketId, Map<String, dynamic> payload) async {
    if (_demo != null) return _demo!.addReport(ticketId, payload);
    final data = await _request('POST', '/api/tickets/$ticketId/reports', body: payload);
    return TaskReport.fromJson(data['report'] as Map<String, dynamic>);
  }

  Future<TicketNote> addTicketNote(int ticketId, String content, {bool isInternal = true}) async {
    if (_demo != null) return _demo!.addTicketNote(ticketId, content, isInternal);
    final data = await _request('POST', '/api/tickets/$ticketId/notes', body: {
      'content': content,
      'is_internal': isInternal,
    });
    return TicketNote.fromJson(data['note'] as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> getMapOverview() async {
    if (_demo != null) return _demo!.getMapOverview();
    final data = await _request('GET', '/api/map/overview');
    return {
      'zone': data['zone'] == null ? null : GeofenceZone.fromJson(data['zone'] as Map<String, dynamic>),
      'technicians': (data['technicians'] as List<dynamic>)
          .map((e) => Employee.fromJson(e as Map<String, dynamic>))
          .toList(),
      'tasks': (data['tasks'] as List<dynamic>).map((e) => Ticket.fromJson(e as Map<String, dynamic>)).toList(),
      'nearbyAlerts': (data['nearbyAlerts'] as List<dynamic>? ?? [])
          .map((e) => NearbyAlert.fromJson(e as Map<String, dynamic>))
          .toList(),
    };
  }

  Future<List<TechnicianEvaluation>> getEvaluations() async {
    if (_demo != null) return _demo!.getEvaluations();
    final data = await _request('GET', '/api/evaluations');
    return (data['evaluations'] as List<dynamic>)
        .map((e) => TechnicianEvaluation.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Map<String, dynamic>> getTicketVisits(int ticketId) async {
    if (_demo != null) return _demo!.getTicketVisits(ticketId);
    return _request('GET', '/api/tickets/$ticketId/visits');
  }

  Future<Map<String, dynamic>> recordTicketVisit(
    int ticketId, {
    required String action,
    int durationMinutes = 0,
    String postponeReason = '',
    String nextVisitAt = '',
  }) async {
    if (_demo != null) {
      return _demo!.recordTicketVisit(
        ticketId,
        action: action,
        durationMinutes: durationMinutes,
        postponeReason: postponeReason,
        nextVisitAt: nextVisitAt,
      );
    }
    return _request('POST', '/api/tickets/$ticketId/visits', body: {
      'action': action,
      'duration_minutes': durationMinutes,
      'postpone_reason': postponeReason,
      'next_visit_at': nextVisitAt,
    });
  }

  Future<Map<String, dynamic>> getPointsLeaderboard({String period = 'month', String? value}) async {
    if (_demo != null) return _demo!.getPointsLeaderboard(period: period, value: value);
    final query = <String, String>{'period': period};
    if (value != null && value.isNotEmpty) query['value'] = value;
    return _request('GET', '/api/evaluations/points', query: query);
  }

  Future<Map<String, dynamic>> getPenaltyHistory(int employeeId, {String? reasonCode}) async {
    if (_demo != null) return _demo!.getPenaltyHistory(employeeId, reasonCode: reasonCode);
    final query = <String, String>{};
    if (reasonCode != null && reasonCode.isNotEmpty) query['reason_code'] = reasonCode;
    return _request('GET', '/api/evaluations/penalties/$employeeId', query: query);
  }

  Future<Map<String, dynamic>> issuePenalty({
    required int employeeId,
    required String reasonCode,
    required String reasonLabel,
    int? pointsDeducted,
    String note = '',
  }) async {
    if (_demo != null) {
      return _demo!.issuePenalty(
        employeeId: employeeId,
        reasonCode: reasonCode,
        reasonLabel: reasonLabel,
        pointsDeducted: pointsDeducted,
        note: note,
      );
    }
    return _request('POST', '/api/evaluations/penalties', body: {
      'employee_id': employeeId,
      'reason_code': reasonCode,
      'reason_label': reasonLabel,
      'points_deducted': ?pointsDeducted,
      'note': note,
    });
  }

  Future<Map<String, dynamic>> getAttendance() async {
    if (_demo != null) return _demo!.getAttendance();
    return _request('GET', '/api/attendance');
  }

  Future<String> checkIn({double? lat, double? lng, String notes = '', String outsideReason = ''}) async {
    if (_demo != null) {
      try {
        return _demo!.checkIn(lat: lat, lng: lng, outsideReason: outsideReason);
      } catch (e) {
        throw ApiException(e.toString().replaceFirst('Exception: ', ''));
      }
    }
    final data = await _request('POST', '/api/attendance/check-in', body: {
      'lat': lat,
      'lng': lng,
      'notes': notes,
      if (outsideReason.trim().isNotEmpty) 'outside_reason': outsideReason.trim(),
    });
    return (data['message'] as String?) ?? 'تم تسجيل الحضور';
  }

  Future<String> reviewOutsideAttendance(
    int attendanceId, {
    required String decision,
    String reviewNote = '',
    String kind = 'check_in',
  }) async {
    if (_demo != null) {
      return _demo!.reviewOutsideAttendance(attendanceId, decision: decision, reviewNote: reviewNote);
    }
    final data = await _request('POST', '/api/attendance/$attendanceId/review-outside', body: {
      'decision': decision,
      'review_note': reviewNote,
      'kind': kind,
    });
    return (data['message'] as String?) ?? 'تمت المراجعة';
  }

  Future<String> checkOut({double? lat, double? lng, String? outsideReason}) async {
    if (_demo != null) return _demo!.checkOut();
    final data = await _request('POST', '/api/attendance/check-out', body: {
      'lat': ?lat,
      'lng': ?lng,
      if (outsideReason != null && outsideReason.trim().isNotEmpty) 'outside_reason': outsideReason.trim(),
    });
    return (data['message'] as String?) ?? 'تم تسجيل الانصراف';
  }

  Future<Map<String, dynamic>> getAttendanceRules() async {
    final data = await _request('GET', '/api/attendance/rules');
    return Map<String, dynamic>.from((data['rules'] as Map?) ?? {});
  }

  Future<Map<String, dynamic>> updateAttendanceRules({
    required String latestCheckInTime,
    required String latestCheckOutTime,
    required bool enforceCheckoutZone,
    required int timezoneOffsetMinutes,
  }) async {
    return _request('PUT', '/api/attendance/rules', body: {
      'latest_check_in_time': latestCheckInTime.trim(),
      'latest_check_out_time': latestCheckOutTime.trim(),
      'enforce_checkout_zone': enforceCheckoutZone,
      'timezone_offset_minutes': timezoneOffsetMinutes,
    });
  }

  Future<List<InternalRequest>> getInternalRequests() async {
    if (_demo != null) return _demo!.getInternalRequests();
    final data = await _request('GET', '/api/internal-requests');
    return (data['requests'] as List<dynamic>)
        .map((e) => InternalRequest.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<InternalRequest> createInternalRequest(Map<String, dynamic> payload) async {
    if (_demo != null) return _demo!.createInternalRequest(payload);
    final data = await _request('POST', '/api/internal-requests', body: payload);
    return InternalRequest.fromJson(data['request'] as Map<String, dynamic>);
  }

  Future<InternalRequest> updateInternalRequestStatus(
    int id,
    String status, {
    String resolutionNote = '',
    String rejectionReason = '',
    int? assignedTo,
  }) async {
    if (_demo != null) {
      return _demo!.updateInternalRequestStatus(
        id,
        status,
        resolutionNote: resolutionNote,
        rejectionReason: rejectionReason,
        assignedTo: assignedTo,
      );
    }
    final data = await _request('PATCH', '/api/internal-requests/$id', body: {
      'status': status,
      if (resolutionNote.trim().isNotEmpty) 'resolution_note': resolutionNote.trim(),
      if (rejectionReason.trim().isNotEmpty) 'rejection_reason': rejectionReason.trim(),
      'assigned_to': ?assignedTo,
    });
    return InternalRequest.fromJson(data['request'] as Map<String, dynamic>);
  }

  Future<InternalRequest> transferInternalRequest(int id, int toDepartmentId, {String reason = ''}) async {
    if (_demo != null) return _demo!.transferInternalRequest(id, toDepartmentId, reason);
    final data = await _request('POST', '/api/internal-requests/$id/transfer', body: {
      'to_department_id': toDepartmentId,
      'reason': reason,
    });
    return InternalRequest.fromJson(data['request'] as Map<String, dynamic>);
  }

  Future<List<LeaveRequest>> getLeaves() async {
    if (_demo != null) return _demo!.getLeaves();
    final data = await _request('GET', '/api/leaves');
    return (data['leaves'] as List<dynamic>)
        .map((e) => LeaveRequest.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<LeaveRequest> createLeave(Map<String, dynamic> payload) async {
    if (_demo != null) return _demo!.createLeave(payload);
    final data = await _request('POST', '/api/leaves', body: payload);
    return LeaveRequest.fromJson(data['leave'] as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> getAttendanceSchedule({String? startDate, int days = 7}) async {
    if (_demo != null) return _demo!.getAttendanceSchedule(startDate: startDate, days: days);
    final query = <String, String>{'days': '$days'};
    if (startDate != null && startDate.isNotEmpty) query['start_date'] = startDate;
    return _request('GET', '/api/attendance/schedule', query: query);
  }

  Future<String> updateScheduleCell({
    required int employeeId,
    required String workDate,
    required String status,
    String shiftStart = '',
    String note = '',
  }) async {
    if (_demo != null) {
      return _demo!.updateScheduleCell(
        employeeId: employeeId,
        workDate: workDate,
        status: status,
        shiftStart: shiftStart,
        note: note,
      );
    }
    final data = await _request('PUT', '/api/attendance/schedule/cell', body: {
      'employee_id': employeeId,
      'work_date': workDate,
      'status': status,
      'shift_start': shiftStart,
      'note': note,
    });
    return (data['message'] as String?) ?? 'تم تحديث الجدول';
  }

  Future<String> bulkFillSchedule({
    required int employeeId,
    required String startDate,
    required int days,
    required List<int> offWeekdays,
    String shiftStart = '09:00',
  }) async {
    if (_demo != null) {
      return _demo!.bulkFillSchedule(
        employeeId: employeeId,
        startDate: startDate,
        days: days,
        offWeekdays: offWeekdays,
        shiftStart: shiftStart,
      );
    }
    final data = await _request('POST', '/api/attendance/schedule/bulk-fill', body: {
      'employee_id': employeeId,
      'start_date': startDate,
      'days': days,
      'off_weekdays': offWeekdays,
      'shift_start': shiftStart,
    });
    return (data['message'] as String?) ?? 'تم تنسيق الجدول بنجاح';
  }

  Future<List<Map<String, dynamic>>> getScheduleRequests() async {
    if (_demo != null) return _demo!.getScheduleRequests();
    final data = await _request('GET', '/api/attendance/schedule-requests');
    return (data['requests'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<Map<String, dynamic>> createScheduleRequest(Map<String, dynamic> payload) async {
    if (_demo != null) return _demo!.createScheduleRequest(payload);
    final data = await _request('POST', '/api/attendance/schedule-requests', body: payload);
    return Map<String, dynamic>.from(data['request'] as Map);
  }

  Future<Map<String, dynamic>> reviewSwapAsPeer(
    int id, {
    required String decision,
    String peerNote = '',
  }) async {
    if (_demo != null) return _demo!.reviewSwapAsPeer(id, decision: decision, peerNote: peerNote);
    final data = await _request('PATCH', '/api/attendance/schedule-requests/$id/peer', body: {
      'decision': decision,
      'peer_note': peerNote,
    });
    return Map<String, dynamic>.from(data['request'] as Map);
  }

  Future<Map<String, dynamic>> reviewScheduleRequest(
    int id, {
    required String status,
    List<String>? approvedDates,
    String? approvedTime,
    String? swapDate,
    String reviewNote = '',
  }) async {
    if (_demo != null) {
      return _demo!.reviewScheduleRequest(
        id,
        status: status,
        approvedDates: approvedDates,
        approvedTime: approvedTime,
        swapDate: swapDate,
        reviewNote: reviewNote,
      );
    }
    final body = <String, dynamic>{'status': status, 'review_note': reviewNote};
    if (approvedDates != null) body['approved_dates'] = approvedDates;
    if (approvedTime != null) body['approved_time'] = approvedTime;
    if (swapDate != null) body['swap_date'] = swapDate;
    final data = await _request('PATCH', '/api/attendance/schedule-requests/$id/review', body: body);
    return Map<String, dynamic>.from(data['request'] as Map);
  }

  Future<LeaveRequest> reviewLeave(int id, String status, {String note = '', List<String>? approvedDates}) async {
    if (_demo != null) return _demo!.reviewLeave(id, status, note, approvedDates: approvedDates);
    final body = <String, dynamic>{'status': status, 'review_note': note};
    if (approvedDates != null) body['approved_dates'] = approvedDates;
    final data = await _request('PATCH', '/api/leaves/$id', body: body);
    return LeaveRequest.fromJson(data['leave'] as Map<String, dynamic>);
  }

  Future<(int, List<AppNotification>)> getNotifications() async {
    if (_demo != null) return _demo!.getNotifications();
    final data = await _request('GET', '/api/notifications');
    final unread = (data['unreadCount'] ?? 0) as int;
    final list = (data['notifications'] as List<dynamic>)
        .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
        .toList();
    return (unread, list);
  }

  Future<void> markNotificationRead(int id) async {
    if (_demo != null) {
      _demo!.markRead(id);
      return;
    }
    await _request('PATCH', '/api/notifications/$id/read');
  }

  Future<void> markAllNotificationsRead() async {
    if (_demo != null) {
      _demo!.markAllRead();
      return;
    }
    await _request('POST', '/api/notifications/read-all');
  }

  Future<String> scanNearby({double radiusKm = 3}) async {
    if (_demo != null) return _demo!.scanNearby(radiusKm: radiusKm);
    final data = await _request('POST', '/api/map/scan-nearby', body: {'radius_km': radiusKm});
    return (data['message'] as String?) ?? 'تم فحص القرب الجغرافي';
  }

  Future<Map<String, dynamic>> getClientProfile() async {
    if (_demo != null) return _demo!.getClientProfile();
    final data = await _request('GET', '/api/client/profile');
    return {
      'company_name': (data['client']?['company_name'] ?? '') as String,
      'branch_count': (data['client']?['branch_count'] ?? 0) as int,
      'branches': (data['branches'] as List<dynamic>? ?? [])
          .map((e) => ClientBranch.fromJson(e as Map<String, dynamic>))
          .toList(),
      'contacts': (data['contacts'] as List<dynamic>? ?? [])
          .map((e) => ClientContact.fromJson(e as Map<String, dynamic>))
          .toList(),
    };
  }

  Future<ClientBranch> addClientBranch({required String name, String address = ''}) async {
    if (_demo != null) return _demo!.addClientBranch(name: name, address: address);
    final data = await _request('POST', '/api/client/branches', body: {'name': name, 'address': address});
    return ClientBranch.fromJson(data['branch'] as Map<String, dynamic>);
  }

  Future<ClientContact> addClientContact({required String fullName, String phone = '', String roleLabel = 'مسؤول فرع'}) async {
    if (_demo != null) return _demo!.addClientContact(fullName: fullName, phone: phone, roleLabel: roleLabel);
    final data = await _request('POST', '/api/client/contacts', body: {
      'full_name': fullName,
      'phone': phone,
      'role_label': roleLabel,
    });
    return ClientContact.fromJson(data['contact'] as Map<String, dynamic>);
  }

  Future<List<Map<String, dynamic>>> getClientTickets() async {
    if (_demo != null) return _demo!.getClientTickets();
    final data = await _request('GET', '/api/client/tickets');
    return (data['tickets'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<String> createClientTicket(Map<String, dynamic> payload) async {
    if (_demo != null) return _demo!.createClientTicket(payload);
    final data = await _request('POST', '/api/client/tickets', body: payload);
    return (data['message'] as String?) ?? 'تم إرسال طلب الصيانة بنجاح';
  }

  Future<MediaStats> getMediaStats() async {
    if (_demo != null) return _demo!.getMediaStats();
    final data = await _request('GET', '/api/media/stats');
    return MediaStats.fromJson(data);
  }

  Future<String> saveMediaSettings({required int retentionDays, required int warnDays}) async {
    if (_demo != null) return _demo!.saveMediaSettings(retentionDays: retentionDays, warnDays: warnDays);
    final data = await _request('PUT', '/api/media/settings', body: {
      'retention_days': retentionDays,
      'warn_days': warnDays,
    });
    return (data['message'] as String?) ?? 'تم الحفظ';
  }

  Future<String> notifyExpiringMedia() async {
    if (_demo != null) return _demo!.notifyExpiringMedia();
    final data = await _request('POST', '/api/media/notify-expiring');
    return (data['message'] as String?) ?? 'تم إرسال التنبيه';
  }

  Future<Map<String, dynamic>> getBackupManifest() async {
    if (_demo != null) return _demo!.getBackupManifest();
    return _request('GET', '/api/media/backup-manifest');
  }

  Future<String> cleanupExpiredMedia() async {
    if (_demo != null) return _demo!.cleanupExpiredMedia();
    final data = await _request('POST', '/api/media/cleanup');
    return (data['message'] as String?) ?? 'تم التنظيف';
  }

  // v2.17.0: Inventory, Client E-Signature & Rating, Device Token, Admin Backup
  Future<Map<String, dynamic>> getInventory({bool lowOnly = false}) async {
    if (_demo != null) return _demo!.getInventory(lowOnly: lowOnly);
    return _request('GET', '/api/inventory', query: lowOnly ? {'low_only': '1'} : null);
  }

  Future<Map<String, dynamic>> createInventoryItem({
    required String name,
    String sku = '',
    int quantity = 0,
    int minQuantity = 3,
    double unitPrice = 0,
  }) async {
    if (_demo != null) {
      return _demo!.createInventoryItem(
        name: name,
        sku: sku,
        quantity: quantity,
        minQuantity: minQuantity,
        unitPrice: unitPrice,
      );
    }
    return _request('POST', '/api/inventory', body: {
      'name': name,
      'sku': sku,
      'quantity': quantity,
      'min_quantity': minQuantity,
      'unit_price': unitPrice,
    });
  }

  Future<Map<String, dynamic>> adjustInventory(int id, int delta) async {
    if (_demo != null) return _demo!.adjustInventory(id, delta);
    return _request('POST', '/api/inventory/$id/adjust', body: {'delta': delta});
  }

  Future<Map<String, dynamic>> signAndRateTicket(
    int ticketId, {
    required int rating,
    required String signatureText,
    String feedback = '',
  }) async {
    if (_demo != null) {
      return _demo!.signAndRateTicket(
        ticketId,
        rating: rating,
        signatureText: signatureText,
        feedback: feedback,
      );
    }
    return _request('POST', '/api/tickets/$ticketId/sign-and-rate', body: {
      'rating': rating,
      'signature_text': signatureText,
      'feedback': feedback,
    });
  }

  Future<Map<String, dynamic>> registerDeviceToken(String token, {String platform = 'android'}) async {
    if (_demo != null) return _demo!.registerDeviceToken(token, platform: platform);
    return _request('POST', '/api/notifications/device-token', body: {
      'token': token,
      'platform': platform,
    });
  }

  Future<Map<String, dynamic>> createAdminBackup() async {
    if (_demo != null) return _demo!.createAdminBackup();
    return _request('POST', '/api/admin/backup');
  }

  // v2.18.0: Smart Arabic AI Help Assistant
  Future<Map<String, dynamic>> askHelp(String question, {String currentScreen = ''}) async {
    if (_demo != null) {
      return _demo!.askHelp(question, currentScreen: currentScreen);
    }
    return _request('POST', '/api/help/ask', body: {
      'question': question,
      'current_screen': currentScreen,
    });
  }

  // v2.19.0: Orders Monitor & Theme Presets
  Future<Map<String, dynamic>> getMonitorOverview() async {
    if (_demo != null) return _demo!.getMonitorOverview();
    return _request('GET', '/api/monitor/overview');
  }

  Future<Map<String, dynamic>> createMonitorReport({
    required int ticketId,
    required String summary,
    String severity = 'warning',
    String category = 'delay',
  }) async {
    if (_demo != null) {
      return _demo!.createMonitorReport(
        ticketId: ticketId,
        summary: summary,
        severity: severity,
        category: category,
      );
    }
    return _request('POST', '/api/monitor/reports', body: {
      'ticket_id': ticketId,
      'summary': summary,
      'severity': severity,
      'category': category,
    });
  }

  Future<Map<String, dynamic>> getThemeConfig() async {
    if (_demo != null) return _demo!.getThemeConfig();
    return _request('GET', '/api/ui/themes');
  }

  Future<Map<String, dynamic>> saveThemeConfig({
    required String defaultTheme,
    required List<String> allowedThemes,
    required bool allowUserSwitch,
  }) async {
    if (_demo != null) {
      return _demo!.saveThemeConfig(
        defaultTheme: defaultTheme,
        allowedThemes: allowedThemes,
        allowUserSwitch: allowUserSwitch,
      );
    }
    return _request('PUT', '/api/ui/themes', body: {
      'default_theme': defaultTheme,
      'allowed_themes': allowedThemes,
      'allow_user_switch': allowUserSwitch,
    });
  }

  // v2.20.0: Task Spare Parts Dispatch, Usage & Return Reconciliation
  Future<Map<String, dynamic>> getTicketParts(int ticketId) async {
    if (_demo != null) return _demo!.getTicketParts(ticketId);
    return _request('GET', '/api/tickets/$ticketId/parts');
  }

  Future<Map<String, dynamic>> dispatchTicketPart(
    int ticketId, {
    required int inventoryItemId,
    required int dispatchedQty,
    int? assignedTo,
    String note = '',
  }) async {
    if (_demo != null) {
      return _demo!.dispatchTicketPart(
        ticketId,
        inventoryItemId: inventoryItemId,
        dispatchedQty: dispatchedQty,
        assignedTo: assignedTo,
        note: note,
      );
    }
    return _request('POST', '/api/tickets/$ticketId/parts', body: {
      'inventory_item_id': inventoryItemId,
      'dispatched_qty': dispatchedQty,
      'assigned_to': ?assignedTo,
      'note': note,
    });
  }

  Future<Map<String, dynamic>> recordTicketPartsUsage(
    int ticketId, {
    required List<Map<String, dynamic>> usages,
  }) async {
    if (_demo != null) {
      return _demo!.recordTicketPartsUsage(ticketId, usages: usages);
    }
    return _request('POST', '/api/tickets/$ticketId/parts/usage', body: {
      'usages': usages,
    });
  }

  Future<Map<String, dynamic>> approveTicketPartsReturn(int ticketId) async {
    if (_demo != null) return _demo!.approveTicketPartsReturn(ticketId);
    return _request('POST', '/api/tickets/$ticketId/parts/approve-return');
  }

  // v2.21.0: 4-Part Task Time Breakdown Report
  Future<Map<String, dynamic>> getTicketTimeReport(int ticketId) async {
    if (_demo != null) return _demo!.getTicketTimeReport(ticketId);
    return _request('GET', '/api/tickets/$ticketId/time-report');
  }

  // v2.25.0: Self-service credentials update (email / password)
  Future<Map<String, dynamic>> updateMyCredentials({
    required String currentPassword,
    String? email,
    String? newPassword,
  }) async {
    if (_demo != null) {
      throw ApiException('تغيير بيانات الدخول متاح عند الاتصال بالخادم الحقيقي فقط.');
    }
    final res = await _request('PUT', '/api/auth/me/credentials', body: {
      'current_password': currentPassword,
      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      if (newPassword != null && newPassword.isNotEmpty) 'new_password': newPassword,
    });
    final newToken = res['token'] as String?;
    if (newToken != null && newToken.isNotEmpty) {
      _token = newToken;
    }
    return res;
  }

  // v2.25.0: Exclusive Owner Controls
  Future<Map<String, dynamic>> getOwnerStatus() async {
    return _request('GET', '/api/owner/status');
  }

  Future<Map<String, dynamic>> createOwnerBackup() async {
    return _request('POST', '/api/owner/backup');
  }

  Future<Map<String, dynamic>> restoreOwnerBackup({
    required String filename,
    required String ownerCode,
  }) async {
    return _request('POST', '/api/owner/backups/restore', body: {
      'filename': filename,
      'owner_code': ownerCode.trim(),
    });
  }

  Future<Map<String, dynamic>> wipeDatabase({required String ownerCode}) async {
    return _request('POST', '/api/owner/wipe', body: {
      'owner_code': ownerCode.trim(),
    });
  }

  Future<Map<String, dynamic>> initOwnerData({
    required String mode, // 'clean' | 'demo'
    required String ownerCode,
    String? adminEmail,
    String? adminPassword,
    String? adminName,
  }) async {
    final res = await _request('POST', '/api/owner/init-data', body: {
      'mode': mode,
      'owner_code': ownerCode.trim(),
      if (adminEmail != null && adminEmail.trim().isNotEmpty) 'admin_email': adminEmail.trim(),
      if (adminPassword != null && adminPassword.isNotEmpty) 'admin_password': adminPassword,
      if (adminName != null && adminName.trim().isNotEmpty) 'admin_name': adminName.trim(),
    });
    final newToken = res['token'] as String?;
    if (newToken != null && newToken.isNotEmpty) {
      _token = newToken;
    }
    return res;
  }

  String getOwnerBackupDownloadUrl(String filename) {
    return '$baseUrl/api/owner/backups/${Uri.encodeComponent(filename)}/download';
  }

  // v2.26.0: Password recovery (Owner emergency code + User forgot-password requests)
  Future<Employee> recoverOwnerAccount({
    required String ownerCode,
    required String newPassword,
    String? newEmail,
  }) async {
    final res = await _request('POST', '/api/auth/owner-recover', body: {
      'owner_code': ownerCode.trim(),
      'new_password': newPassword,
      if (newEmail != null && newEmail.trim().isNotEmpty) 'new_email': newEmail.trim(),
    });
    _token = res['token'] as String?;
    return Employee.fromJson(res['user'] as Map<String, dynamic>);
  }

  Future<String> submitForgotPasswordRequest({
    required String email,
    String? note,
  }) async {
    final res = await _request('POST', '/api/auth/forgot-password', body: {
      'email': email.trim(),
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    });
    return (res['message'] ?? 'تم إرسال طلب استعادة كلمة المرور للإدارة.') as String;
  }

  Future<List<Map<String, dynamic>>> getPasswordResetRequests() async {
    final res = await _request('GET', '/api/admin/password-reset-requests');
    return ((res['requests'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<Map<String, dynamic>> resolvePasswordResetRequest({
    required int id,
    required String action, // 'approve' | 'reject'
    String? newPassword,
    String? reviewNote,
  }) async {
    return _request('POST', '/api/admin/password-reset-requests/$id/resolve', body: {
      'action': action,
      if (newPassword != null && newPassword.isNotEmpty) 'new_password': newPassword,
      if (reviewNote != null && reviewNote.trim().isNotEmpty) 'review_note': reviewNote.trim(),
    });
  }
}

