import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import 'schedule_grid_tab.dart';

class AttendanceScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final UiSettings uiSettings;

  const AttendanceScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.uiSettings = const UiSettings(),
  });

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  bool _loading = true;
  bool _acting = false;
  bool _locating = false;
  bool _useRealGps = false;
  bool _simulateInside = true;
  LocationResult? _realGps;
  String? _error;
  GeofenceZone? _zone;
  Map<String, dynamic>? _myToday;
  Map<String, dynamic> _summary = {};
  List<AttendanceRecord> _records = [];
  List<AttendanceRecord> _myHistory = [];
  List<AttendanceRecord> _outsidePending = [];
  List<LeaveRequest> _leaves = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  double get _currentLat {
    if (_useRealGps && _realGps != null) return _realGps!.lat;
    final z = _zone;
    if (z == null) return 30.0444;
    return _simulateInside ? z.lat + 0.0003 : z.lat + 0.012;
  }

  double get _currentLng {
    if (_useRealGps && _realGps != null) return _realGps!.lng;
    final z = _zone;
    if (z == null) return 31.2357;
    return _simulateInside ? z.lng + 0.0002 : z.lng + 0.010;
  }

  Future<void> _captureRealGps() async {
    setState(() => _locating = true);
    try {
      final pos = await LocationService.getCurrentPosition();
      if (!mounted) return;
      setState(() {
        _realGps = pos;
        _useRealGps = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم التقاط GPS الفعلي (${pos.lat.toStringAsFixed(5)}, ${pos.lng.toStringAsFixed(5)}) — الدقة ±${pos.accuracyMeters.round()}م',
          ),
        ),
      );
    } on LocationException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.danger, content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  int get _distanceToZone {
    final z = _zone;
    if (z == null) return 0;
    return haversineMeters(_currentLat, _currentLng, z.lat, z.lng);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final att = await widget.api.getAttendance();
      final leaves = await widget.api.getLeaves();
      if (!mounted) return;
      final recs = (att['records'] as List<dynamic>? ?? [])
          .map((e) => AttendanceRecord.fromJson(e as Map<String, dynamic>))
          .toList();
      final hist = (att['myHistory'] as List<dynamic>? ?? [])
          .map((e) => AttendanceRecord.fromJson(e as Map<String, dynamic>))
          .toList();
      final pendingOut = (att['outsidePending'] as List<dynamic>? ?? [])
          .map((e) => AttendanceRecord.fromJson(e as Map<String, dynamic>))
          .toList();
      final rawZone = att['zone'];
      setState(() {
        _zone = rawZone == null ? null : GeofenceZone.fromJson(rawZone as Map<String, dynamic>);
        _myToday = att['myToday'] as Map<String, dynamic>?;
        _summary = (att['summary'] as Map<String, dynamic>?) ?? {};
        _records = recs;
        _myHistory = hist;
        _outsidePending = pendingOut;
        _leaves = leaves;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _checkIn() async {
    final z = _zone;
    final outside = z != null && _distanceToZone > z.radiusMeters;
    String outsideReason = '';

    if (outside) {
      final ctrl = TextEditingController();
      final res = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('طلب حضور خارج نطاق الشركة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'أنت على بُعد $_distanceToZone م من النطاق المسموح (${z.radiusMeters} م).\nيمكنك إرسال طلب حضور استثنائي بموافقة المدير والمحاسب.',
                style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'سبب التسجيل خارج النطاق *',
                  hintText: 'مثال: توجهت مباشرةً لموقع عميل طارئ...',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                if (ctrl.text.trim().isEmpty) return;
                Navigator.pop(ctx, ctrl.text.trim());
              },
              child: const Text('إرسال الطلب للمراجعة'),
            ),
          ],
        ),
      );
      if (res == null || res.isEmpty) return;
      outsideReason = res;
    }

    setState(() => _acting = true);
    try {
      final msg = await widget.api.checkIn(
        lat: _currentLat,
        lng: _currentLng,
        outsideReason: outsideReason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.danger, content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _reviewOutside(AttendanceRecord r, String decision) async {
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(decision == 'approve' ? 'اعتماد حضور ${r.employeeName}' : 'رفض وتسجيل غياب ${r.employeeName}'),
        content: TextField(
          controller: noteCtrl,
          decoration: const InputDecoration(labelText: 'ملاحظة المراجعة (اختياري)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: decision == 'approve' ? AppColors.success : AppColors.danger,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(decision == 'approve' ? 'موافقة (الوقت الحقيقي)' : 'رفض (غياب)'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        final msg = await widget.api.reviewOutsideAttendance(
          r.id,
          decision: decision,
          reviewNote: noteCtrl.text.trim(),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        _load();
      } on ApiException catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _checkOut() async {
    setState(() => _acting = true);
    try {
      final msg = await widget.api.checkOut();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _editGeofence() async {
    final z = _zone;
    final nameCtrl = TextEditingController(text: z?.name ?? 'المقر الرئيسي');
    final addrCtrl = TextEditingController(text: z?.address ?? '');
    final latCtrl = TextEditingController(text: '${z?.lat ?? 30.0444}');
    final lngCtrl = TextEditingController(text: '${z?.lng ?? 31.2357}');
    final radCtrl = TextEditingController(text: '${z?.radiusMeters ?? 250}');
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
          left: 16,
          right: 16,
          top: 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('تحديد نطاق الحضور للشركة (النطاق الجغرافي)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم النطاق / الفرع')),
              const SizedBox(height: 10),
              TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'العنوان')),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: latCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'خط العرض Lat'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: lngCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'خط الطول Lng'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  try {
                    final pos = await LocationService.getCurrentPosition();
                    latCtrl.text = pos.lat.toStringAsFixed(6);
                    lngCtrl.text = pos.lng.toStringAsFixed(6);
                  } on LocationException catch (e) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(backgroundColor: AppColors.danger, content: Text(e.message)),
                      );
                    }
                  }
                },
                icon: const Icon(Icons.my_location_rounded, size: 18),
                label: const Text('تحديد مركز النطاق الجغرافي من موقعي الحالي (GPS)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: radCtrl,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'نصف القطر المسموح (بالمتر)'),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () async {
                  await widget.api.saveGeofence(
                    name: nameCtrl.text.trim(),
                    address: addrCtrl.text.trim(),
                    lat: double.tryParse(latCtrl.text) ?? 30.0444,
                    lng: double.tryParse(lngCtrl.text) ?? 31.2357,
                    radiusMeters: int.tryParse(radCtrl.text) ?? 250,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                },
                child: const Text('حفظ النطاق الجغرافي لكل الفريق'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved == true) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث النطاق الجغرافي للحضور بنجاح')));
      _load();
    }
  }

  Future<void> _reviewLeave(LeaveRequest leave, String decision) async {
    final noteCtrl = TextEditingController();
    List<String>? approvedDates;

    if (decision == 'approved') {
      final candidateDays = leave.selectedDates.isNotEmpty
          ? List<String>.from(leave.selectedDates)
          : <String>[leave.startDate];
      final picked = Set<String>.from(candidateDays);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: Text('مراجعة إجازة ${leave.employeeName}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'يمكنك اعتماد كل الأيام المطلوبة أو تعديل الأيام بإلغاء تحديد أي يوم:',
                    style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: candidateDays.map((day) {
                      final isSelected = picked.contains(day);
                      return FilterChip(
                        label: Text(day, textDirection: TextDirection.ltr),
                        selected: isSelected,
                        selectedColor: AppColors.successSoft,
                        checkmarkColor: AppColors.success,
                        onSelected: (val) => setDialogState(() {
                          if (val) {
                            picked.add(day);
                          } else {
                            picked.remove(day);
                          }
                        }),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(labelText: 'ملاحظة للموظف (اختياري)'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                onPressed: picked.isEmpty ? null : () => Navigator.pop(ctx, true),
                child: Text('موافقة (${picked.length} يوم)'),
              ),
            ],
          ),
        ),
      );
      if (confirmed != true) return;
      approvedDates = picked.toList()..sort();
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('رفض إجازة ${leave.employeeName}'),
          content: TextField(
            controller: noteCtrl,
            decoration: const InputDecoration(labelText: 'سبب الرفض (اختياري)'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تأكيد الرفض'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      await widget.api.reviewLeave(
        leave.id,
        decision,
        note: noteCtrl.text.trim(),
        approvedDates: approvedDates,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            decision == 'approved'
                ? 'تمت الموافقة على ${approvedDates?.length ?? 0} يوم وتحديث الجدول'
                : 'تم رفض طلب الإجازة',
          ),
        ),
      );
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _openRequestLeave() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _LeaveRequestSheet(api: widget.api),
    );
    if (ok == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final canViewAll = widget.currentUser.isManager || widget.currentUser.can('view_all_attendance');
    final showLeaves = canViewAll
        ? widget.currentUser.departmentSettings.showLeaves
        : (widget.uiSettings.techShowLeaves && widget.currentUser.departmentSettings.showLeaves);

    return DefaultTabController(
      length: showLeaves ? 3 : 2,
      child: Column(
        children: [
          Material(
            color: AppColors.surface,
            child: TabBar(
              labelColor: AppColors.primary,
              indicatorColor: AppColors.primary,
              tabs: [
                const Tab(text: 'الحضور الجغرافي', icon: Icon(Icons.my_location_rounded, size: 20)),
                const Tab(text: 'الجدول', icon: Icon(Icons.calendar_view_week_rounded, size: 20)),
                if (showLeaves)
                  const Tab(text: 'الإجازات والأذونات', icon: Icon(Icons.event_available_outlined, size: 20)),
              ],
            ),
          ),
          Expanded(
            child: _loading && _records.isEmpty && _myHistory.isEmpty && _leaves.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : _error != null && _records.isEmpty && _myHistory.isEmpty
                    ? ErrorBanner(message: _error!, onRetry: _load)
                    : TabBarView(
                        children: [
                          _buildAttendanceTab(),
                          ScheduleGridTab(api: widget.api, currentUser: widget.currentUser),
                          if (showLeaves) _buildLeavesTab(),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttendanceTab() {
    final checkInIso = _myToday?['check_in'] as String?;
    final checkOutIso = _myToday?['check_out'] as String?;
    final hasCheckedIn = checkInIso != null;
    final hasCheckedOut = checkOutIso != null;
    final dist = _distanceToZone;
    final inside = _zone == null || dist <= _zone!.radiusMeters;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (_zone != null)
            Card(
              color: inside ? AppColors.successSoft.withValues(alpha: 0.4) : AppColors.dangerSoft.withValues(alpha: 0.45),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          inside ? Icons.verified_user_rounded : Icons.location_off_rounded,
                          color: inside ? AppColors.success : AppColors.danger,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _zone!.name,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                          ),
                        ),
                        if (widget.currentUser.can('manage_geofence'))
                          TextButton.icon(
                            onPressed: _editGeofence,
                            icon: const Icon(Icons.edit_location_alt_outlined, size: 17),
                            label: const Text('تعديل النطاق الجغرافي'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'المسافة الحالية: $dist م • النطاق المسموح: ${_zone!.radiusMeters} م',
                      style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ActionChip(
                          avatar: _locating
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.gps_fixed_rounded, size: 16, color: AppColors.primary),
                          label: Text(_useRealGps ? 'GPS الفعلي (مفعّل)' : 'التقاط GPS الفعلي'),
                          onPressed: _locating ? null : _captureRealGps,
                        ),
                        ChoiceChip(
                          label: const Text('محاكاة: داخل نطاق الشركة'),
                          selected: !_useRealGps && _simulateInside,
                          onSelected: (_) => setState(() {
                            _useRealGps = false;
                            _simulateInside = true;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('محاكاة: خارج نطاق الشركة'),
                          selected: !_useRealGps && !_simulateInside,
                          onSelected: (_) => setState(() {
                            _useRealGps = false;
                            _simulateInside = false;
                          }),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(widget.currentUser.shiftName ?? 'الوردية الصباحية', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      StatusBadge(
                        label: inside ? 'داخل النطاق' : 'خارج النطاق',
                        color: inside ? AppColors.success : AppColors.danger,
                        backgroundColor: inside ? AppColors.successSoft : AppColors.dangerSoft,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: _TimeTile(label: 'الحضور', time: MasarLabels.formatIsoTime(checkInIso))),
                      const SizedBox(width: 10),
                      Expanded(child: _TimeTile(label: 'الانصراف', time: MasarLabels.formatIsoTime(checkOutIso))),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!hasCheckedIn)
                    FilledButton.icon(
                      style: inside ? null : FilledButton.styleFrom(backgroundColor: AppColors.warning),
                      onPressed: _acting ? null : _checkIn,
                      icon: Icon(inside ? Icons.login_rounded : Icons.edit_location_alt_outlined),
                      label: Text(inside ? 'تسجيل الحضور داخل نطاق الشركة' : 'طلب حضور خارج النطاق (مع ذكر السبب)'),
                    )
                  else if (!hasCheckedOut)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.secondary),
                      onPressed: _acting ? null : _checkOut,
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('تسجيل الانصراف'),
                    )
                  else
                    const Text(
                      'تم تسجيل حضورك وانصرافك لهذا اليوم بنجاح.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.success, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
            ),
          ),
          if (widget.currentUser.can('approve_outside_attendance') && _outsidePending.isNotEmpty) ...[
            const SizedBox(height: 14),
            SectionHeader(title: 'طلبات حضور خارج النطاق (${_outsidePending.length})'),
            const SizedBox(height: 8),
            ..._outsidePending.map((r) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    color: AppColors.warningSoft.withValues(alpha: 0.45),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              EmployeeAvatar(name: r.employeeName, hexColor: r.avatarColor, radius: 18),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(r.employeeName, style: const TextStyle(fontWeight: FontWeight.w800)),
                                    Text(
                                      'الوقت الحقيقي: ${MasarLabels.formatIsoTime(r.checkIn)} • المسافة: ${r.distanceMeters ?? 0} م',
                                      style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                              const StatusBadge(
                                label: 'معلق',
                                color: AppColors.warning,
                                backgroundColor: AppColors.warningSoft,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text('السبب: ${r.outsideReason}', style: const TextStyle(fontWeight: FontWeight.w600)),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                                  onPressed: () => _reviewOutside(r, 'approve'),
                                  icon: const Icon(Icons.check_rounded, size: 18),
                                  label: const Text('موافقة (الوقت الحقيقي)'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _reviewOutside(r, 'reject'),
                                  icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.danger),
                                  label: const Text('رفض (غياب)', style: TextStyle(color: AppColors.danger)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                )),
          ],
          if (widget.currentUser.isManager || widget.uiSettings.techShowAttendanceHistory) ...[
            const SizedBox(height: 14),
            const SectionHeader(title: 'أوقات حضوري وانصرافي'),
            const SizedBox(height: 8),
            if (_myHistory.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('لا توجد سجلات حضور سابقة لك بعد.', style: TextStyle(color: AppColors.textSecondary)),
                ),
              )
            else
              ..._myHistory.map((r) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        leading: const Icon(Icons.access_time_filled_rounded, color: AppColors.primary),
                        title: Text(r.workDate, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          'حضور: ${MasarLabels.formatIsoTime(r.checkIn)}  •  انصراف: ${MasarLabels.formatIsoTime(r.checkOut)}${r.workMinutes > 0 ? "  •  ${MasarLabels.formatMinutes(r.workMinutes)}" : ""}',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        trailing: StatusBadge(
                          label: MasarLabels.attendanceStatus(r.status),
                          color: r.status == 'present' ? AppColors.success : AppColors.warning,
                          backgroundColor: r.status == 'present' ? AppColors.successSoft : AppColors.warningSoft,
                        ),
                      ),
                    ),
                  )),
          ],
          if (widget.currentUser.isManager || widget.currentUser.can('view_all_attendance')) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _MiniStat(label: 'حاضرون', value: '${_summary['presentCount'] ?? 0}', color: AppColors.success)),
                const SizedBox(width: 8),
                Expanded(child: _MiniStat(label: 'متأخرون', value: '${_summary['lateCount'] ?? 0}', color: AppColors.warning)),
                const SizedBox(width: 8),
                Expanded(child: _MiniStat(label: 'إجازة', value: '${_summary['leaveCount'] ?? 0}', color: AppColors.purple)),
              ],
            ),
            const SizedBox(height: 14),
            const SectionHeader(title: 'سجل حضور الفريق اليوم'),
            const SizedBox(height: 8),
            ..._records.map((r) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      leading: EmployeeAvatar(name: r.employeeName, hexColor: r.avatarColor),
                      title: Text(r.employeeName, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(
                        'حضور: ${MasarLabels.formatIsoTime(r.checkIn)} • ${r.distanceMeters != null ? "داخل نطاق الشركة (${r.distanceMeters} م)" : ""}',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      trailing: StatusBadge(
                        label: MasarLabels.attendanceStatus(r.status),
                        color: r.status == 'present' ? AppColors.success : AppColors.warning,
                        backgroundColor: r.status == 'present' ? AppColors.successSoft : AppColors.warningSoft,
                      ),
                    ),
                  ),
                )),
          ],
        ],
      ),
    );
  }

  Widget _buildLeavesTab() {
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: _leaves.isEmpty
            ? const EmptyState(icon: Icons.event_note_outlined, message: 'لا توجد طلبات إجازة حالياً')
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
                itemCount: _leaves.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, idx) {
                  final l = _leaves[idx];
                  final sColor = l.status == 'approved'
                      ? AppColors.success
                      : l.status == 'rejected'
                          ? AppColors.danger
                          : AppColors.warning;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(l.employeeName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                              StatusBadge(label: MasarLabels.leaveStatus(l.status), color: sColor, backgroundColor: sColor.withValues(alpha: 0.14)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l.selectedDates.length > 1
                                ? '${MasarLabels.leaveType(l.leaveType)} • ${l.selectedDates.length} أيام (${l.selectedDates.join("، ")})'
                                : '${MasarLabels.leaveType(l.leaveType)} • ${l.selectedDates.isNotEmpty ? l.selectedDates.first : "${l.startDate} إلى ${l.endDate}"}',
                            style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                          ),
                          const SizedBox(height: 4),
                          Text(l.reason),
                          if (widget.currentUser.can('approve_leaves') && l.status == 'pending') ...[
                            const Divider(height: 18),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton(
                                    style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                                    onPressed: () => _reviewLeave(l, 'approved'),
                                    child: const Text('موافقة / تعديل الأيام'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => _reviewLeave(l, 'rejected'),
                                    child: const Text('رفض', style: TextStyle(color: AppColors.danger)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openRequestLeave,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('طلب إجازة'),
      ),
    );
  }
}

class _TimeTile extends StatelessWidget {
  final String label;
  final String time;
  const _TimeTile({required this.label, required this.time});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(12)),
      child: Column(children: [
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        const SizedBox(height: 2),
        Text(time, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _MiniStat({required this.label, required this.value, required this.color});
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(children: [
          Text(value, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: color)),
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ]),
      ),
    );
  }
}

class _LeaveRequestSheet extends StatefulWidget {
  final MasarApiClient api;
  const _LeaveRequestSheet({required this.api});
  @override
  State<_LeaveRequestSheet> createState() => _LeaveRequestSheetState();
}

class _LeaveRequestSheetState extends State<_LeaveRequestSheet> {
  String _type = 'annual';
  final Set<String> _selectedDates = {
    DateTime.now().toIso8601String().substring(0, 10),
  };
  final _reasonCtrl = TextEditingController();
  bool _saving = false;

  late final List<DateTime> _upcomingDays = List.generate(
    14,
    (i) => DateTime.now().add(Duration(days: i)),
  );

  static String _iso(DateTime d) => d.toIso8601String().substring(0, 10);

  static String _shortLabel(DateTime d) {
    const names = ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'];
    final dayName = names[d.weekday - 1];
    return '$dayName ${d.day}/${d.month}';
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sorted = _selectedDates.toList()..sort();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom + 16, left: 16, right: 16, top: 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('تقديم طلب إجازة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'نوع الطلب'),
              items: ['annual', 'sick', 'emergency', 'permission']
                  .map((t) => DropdownMenuItem(value: t, child: Text(MasarLabels.leaveType(t))))
                  .toList(),
              onChanged: (v) => setState(() => _type = v ?? 'annual'),
            ),
            const SizedBox(height: 12),
            Text(
              'اختر يوماً أو أكثر (${_selectedDates.length} محدد):',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _upcomingDays.map((d) {
                final iso = _iso(d);
                final selected = _selectedDates.contains(iso);
                return FilterChip(
                  label: Text(_shortLabel(d)),
                  selected: selected,
                  selectedColor: AppColors.primarySoft,
                  checkmarkColor: AppColors.primary,
                  onSelected: (val) => setState(() {
                    if (val) {
                      _selectedDates.add(iso);
                    } else if (_selectedDates.length > 1) {
                      _selectedDates.remove(iso);
                    }
                  }),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(controller: _reasonCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'السبب')),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _saving || sorted.isEmpty
                  ? null
                  : () async {
                      if (_reasonCtrl.text.trim().isEmpty) return;
                      setState(() => _saving = true);
                      await widget.api.createLeave({
                        'leave_type': _type,
                        'start_date': sorted.first,
                        'end_date': sorted.last,
                        'selected_dates': sorted,
                        'reason': _reasonCtrl.text.trim(),
                      });
                      if (context.mounted) Navigator.pop(context, true);
                    },
              child: Text('إرسال الطلب (${sorted.length} يوم)'),
            ),
          ],
        ),
      ),
    );
  }
}
