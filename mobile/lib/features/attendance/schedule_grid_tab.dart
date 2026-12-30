import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class ScheduleGridTab extends StatefulWidget {
  final MasarApiClient api;
  final Employee? currentUser;

  const ScheduleGridTab({super.key, required this.api, this.currentUser});

  @override
  State<ScheduleGridTab> createState() => _ScheduleGridTabState();
}

class _ScheduleGridTabState extends State<ScheduleGridTab> {
  bool _loading = true;
  String? _error;
  bool _canEdit = false;
  int _daysCount = 7;
  DateTime _startDate = DateTime.now();
  List<String> _dates = [];
  List<Map<String, dynamic>> _rows = [];
  List<Map<String, dynamic>> _requests = [];
  final Set<String> _selectedDays = {};
  bool _selectMode = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _isoDate(DateTime d) => d.toIso8601String().substring(0, 10);

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.getAttendanceSchedule(
        startDate: _isoDate(_startDate),
        days: _daysCount,
      );
      final reqs = await widget.api.getScheduleRequests();
      if (!mounted) return;
      setState(() {
        _canEdit = data['canEdit'] == true;
        _dates = (data['dates'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
        _rows = (data['rows'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _requests = reqs;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _shiftRange(int delta) {
    setState(() {
      _startDate = _startDate.add(Duration(days: delta * _daysCount));
      _selectedDays.clear();
    });
    _load();
  }

  void _setDaysCount(int days) {
    if (_daysCount == days) return;
    setState(() {
      _daysCount = days;
      _selectedDays.clear();
    });
    _load();
  }

  static String _shortDate(String iso) {
    final parts = iso.split('-');
    if (parts.length != 3) return iso;
    return '${parts[2]}/${parts[1]}';
  }

  static (String, Color, Color) _statusStyle(String status) {
    switch (status) {
      case 'work':
        return ('ع', const Color(0xFF0369A1), const Color(0xFFE0F2FE));
      case 'off':
        return ('ر', const Color(0xFF475569), const Color(0xFFE2E8F0));
      case 'late_approved':
        return ('ت✓', AppColors.warning, AppColors.warningSoft);
      case 'present':
        return ('ح', AppColors.success, AppColors.successSoft);
      case 'late':
        return ('ت', AppColors.warning, AppColors.warningSoft);
      case 'absent':
        return ('غ', AppColors.danger, AppColors.dangerSoft);
      case 'leave':
        return ('إ', AppColors.purple, AppColors.purple.withValues(alpha: 0.14));
      case 'pending_leave':
      case 'pending_late':
      case 'pending_swap':
        return ('؟', const Color(0xFFB45309), const Color(0xFFFEF3C7));
      default:
        return ('—', AppColors.textSecondary, AppColors.background);
    }
  }

  Future<void> _editCell(Map<String, dynamic> row, String date, Map<String, dynamic> cell) async {
    if (!_canEdit) return;
    String selectedStatus = (cell['status'] as String?) ?? 'work';
    if (!['work', 'off', 'late_approved', 'present', 'late', 'absent', 'leave'].contains(selectedStatus)) {
      selectedStatus = 'work';
    }
    final shiftCtrl = TextEditingController(text: (cell['shift_start'] as String?) ?? '09:00');
    final noteCtrl = TextEditingController(text: (cell['note'] as String?) ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('${row['full_name']} — ${_shortDate(date)}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedStatus,
                  decoration: const InputDecoration(labelText: 'حالة اليوم / الخطة'),
                  items: const [
                    DropdownMenuItem(value: 'work', child: Text('عمل مجدول (ع)')),
                    DropdownMenuItem(value: 'off', child: Text('راحة أسبوعية (ر)')),
                    DropdownMenuItem(value: 'late_approved', child: Text('تأخر مسموح (ت✓)')),
                    DropdownMenuItem(value: 'present', child: Text('حاضر فعلياً (ح)')),
                    DropdownMenuItem(value: 'late', child: Text('متأخر (ت)')),
                    DropdownMenuItem(value: 'absent', child: Text('غائب (غ)')),
                    DropdownMenuItem(value: 'leave', child: Text('إجازة معتمدة (إ)')),
                  ],
                  onChanged: (v) => setDialogState(() => selectedStatus = v ?? 'work'),
                ),
                if (selectedStatus == 'work' || selectedStatus == 'late_approved') ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: shiftCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'وقت الحضور (مثال: 09:00 أو 10:15)'),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'ملاحظة للمدير فقط (اختياري)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (saved != true) return;
    try {
      final msg = await widget.api.updateScheduleCell(
        employeeId: row['id'] as int,
        workDate: date,
        status: selectedStatus,
        shiftStart: shiftCtrl.text.trim(),
        note: noteCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _openBulkFill() async {
    if (_rows.isEmpty) return;
    int empId = _rows.first['id'] as int;
    final offDays = <int>{5, 6}; // Fri, Sat
    final shiftCtrl = TextEditingController(text: '09:00');
    const dayLabels = <int, String>{
      0: 'الأحد',
      1: 'الإثنين',
      2: 'الثلاثاء',
      3: 'الأربعاء',
      4: 'الخميس',
      5: 'الجمعة',
      6: 'السبت',
    };

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('تنسيق سريع ($_daysCount يوم)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: empId,
                  decoration: const InputDecoration(labelText: 'الموظف'),
                  items: _rows
                      .map((r) => DropdownMenuItem<int>(
                            value: r['id'] as int,
                            child: Text(r['full_name'] as String),
                          ))
                      .toList(),
                  onChanged: (v) => setDialogState(() => empId = v ?? empId),
                ),
                const SizedBox(height: 12),
                const Text('أيام الراحة الأسبوعية (باقي الأيام تُملأ عمل):', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: dayLabels.entries.map((entry) {
                    final sel = offDays.contains(entry.key);
                    return FilterChip(
                      label: Text(entry.value),
                      selected: sel,
                      onSelected: (v) => setDialogState(() {
                        if (v) {
                          offDays.add(entry.key);
                        } else {
                          offDays.remove(entry.key);
                        }
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: shiftCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'بداية الوردية (مثال: 09:00)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تطبيق على الجدول')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final msg = await widget.api.bulkFillSchedule(
        employeeId: empId,
        startDate: _isoDate(_startDate),
        days: _daysCount,
        offWeekdays: offDays.toList(),
        shiftStart: shiftCtrl.text.trim().isEmpty ? '09:00' : shiftCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _submitEmployeeRequest(String type) async {
    final sorted = _selectedDays.toList()..sort();
    if (sorted.isEmpty) return;

    final reasonCtrl = TextEditingController();
    final timeCtrl = TextEditingController(text: '10:30');
    final myId = widget.currentUser?.id;
    final colleagues = _rows.where((r) => r['id'] != myId).toList();
    int? targetEmpId = colleagues.isNotEmpty ? colleagues.first['id'] as int : null;
    final swapDateCtrl = TextEditingController(text: sorted.first);

    final title = type == 'late'
        ? 'طلب تأخر / إذن'
        : type == 'swap'
            ? 'طلب تبديل إجازة مع زميل'
            : 'طلب إجازة من الجدول';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'الأيام المحددة: ${sorted.map(_shortDate).join("، ")}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary),
                ),
                const SizedBox(height: 10),
                if (type == 'late') ...[
                  TextField(
                    controller: timeCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'وقت الحضور المتوقع (مثال: 10:30)'),
                  ),
                  const SizedBox(height: 10),
                ],
                if (type == 'swap' && colleagues.isNotEmpty) ...[
                  DropdownButtonFormField<int>(
                    initialValue: targetEmpId,
                    decoration: const InputDecoration(labelText: 'الزميل المراد التبديل معه'),
                    items: colleagues
                        .map((c) => DropdownMenuItem<int>(
                              value: c['id'] as int,
                              child: Text(c['full_name'] as String),
                            ))
                        .toList(),
                    onChanged: (v) => setDialogState(() => targetEmpId = v),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: swapDateCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'اليوم البديل من جدول الزميل (YYYY-MM-DD)'),
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: reasonCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'السبب (اختياري)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إرسال الطلب')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.createScheduleRequest({
        'request_type': type,
        'selected_dates': sorted,
        if (type == 'late') 'expected_time': timeCtrl.text.trim(),
        if (type == 'swap') 'target_employee_id': targetEmpId,
        if (type == 'swap') 'swap_date': swapDateCtrl.text.trim(),
        'reason': reasonCtrl.text.trim(),
      });
      if (!mounted) return;
      setState(() {
        _selectedDays.clear();
        _selectMode = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            type == 'swap'
                ? 'تم إرسال طلب التبديل للزميل للموافقة أولاً ثم الإدارة'
                : 'تم إرسال الطلب للإدارة للمراجعة',
          ),
        ),
      );
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _respondAsPeer(Map<String, dynamic> req, String decision) async {
    try {
      await widget.api.reviewSwapAsPeer(req['id'] as int, decision: decision);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(decision == 'approved' ? 'تمت موافقتك وتحويل الطلب للمدير' : 'تم رفض طلب التبديل')),
      );
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _reviewAsManager(Map<String, dynamic> req, String decision) async {
    final reqType = (req['request_type'] as String?) ?? 'leave';
    final dates = (req['selected_dates'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
    final picked = Set<String>.from(dates);
    final timeCtrl = TextEditingController(text: (req['expected_time'] as String?) ?? '10:30');
    final swapDateCtrl = TextEditingController(text: (req['swap_date'] as String?) ?? '');
    final noteCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(decision == 'approved' ? 'موافقة / تعديل الطلب' : 'رفض الطلب'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (decision == 'approved' && reqType == 'leave') ...[
                  const Text('اختر الأيام المعتمدة:', style: TextStyle(fontSize: 13)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: dates.map((d) {
                      final sel = picked.contains(d);
                      return FilterChip(
                        label: Text(_shortDate(d)),
                        selected: sel,
                        onSelected: (v) => setDialogState(() {
                          if (v) {
                            picked.add(d);
                          } else {
                            picked.remove(d);
                          }
                        }),
                      );
                    }).toList(),
                  ),
                ],
                if (decision == 'approved' && reqType == 'late') ...[
                  TextField(
                    controller: timeCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'تعديل وقت الحضور المسموح'),
                  ),
                ],
                if (decision == 'approved' && reqType == 'swap') ...[
                  TextField(
                    controller: swapDateCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'تعديل يوم التبديل البديل (YYYY-MM-DD)'),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: decision == 'approved' ? AppColors.success : AppColors.danger,
              ),
              onPressed: (decision == 'approved' && reqType == 'leave' && picked.isEmpty)
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: Text(decision == 'approved' ? 'اعتماد وتحديث الجدول' : 'تأكيد الرفض'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.reviewScheduleRequest(
        req['id'] as int,
        status: decision,
        approvedDates: reqType == 'leave' ? (picked.toList()..sort()) : null,
        approvedTime: reqType == 'late' ? timeCtrl.text.trim() : null,
        swapDate: reqType == 'swap' ? swapDateCtrl.text.trim() : null,
        reviewNote: noteCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(decision == 'approved' ? 'تم اعتماد الطلب وتحديث الجدول' : 'تم رفض الطلب')),
      );
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _rows.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _rows.isEmpty) {
      return ErrorBanner(message: _error!, onRetry: _load);
    }

    final myId = widget.currentUser?.id;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'جدول المناوبات والإجازات',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                      ),
                      if (_canEdit)
                        FilledButton.tonalIcon(
                          onPressed: _openBulkFill,
                          icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
                          label: const Text('تنسيق سريع'),
                        )
                      else
                        FilterChip(
                          label: Text(_selectMode ? 'إلغاء التحديد' : 'تحديد أيام'),
                          selected: _selectMode,
                          onSelected: (v) => setState(() {
                            _selectMode = v;
                            if (!v) _selectedDays.clear();
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      ChoiceChip(
                        label: const Text('أسبوع'),
                        selected: _daysCount == 7,
                        onSelected: (_) => _setDaysCount(7),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('شهر'),
                        selected: _daysCount == 30,
                        onSelected: (_) => _setDaysCount(30),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'السابق',
                        onPressed: () => _shiftRange(-1),
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                      IconButton(
                        tooltip: 'التالي',
                        onPressed: () => _shiftRange(1),
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _canEdit
                        ? 'اضغط على أي خلية لتنسيق العمل أو الراحة أو الحضور يومياً.'
                        : 'اضغط «تحديد أيام» ثم اختر يوماً أو أكثر من صفّك لطلب إجازة أو تأخر أو تبديل مع زميل.',
                    style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 8),
                  const Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _LegendChip(code: 'ع', label: 'عمل', color: Color(0xFF0369A1)),
                      _LegendChip(code: 'ر', label: 'راحة', color: Color(0xFF475569)),
                      _LegendChip(code: 'ح', label: 'حاضر', color: AppColors.success),
                      _LegendChip(code: 'ت', label: 'متأخر', color: AppColors.warning),
                      _LegendChip(code: 'إ', label: 'إجازة', color: AppColors.purple),
                      _LegendChip(code: 'غ', label: 'غائب', color: AppColors.danger),
                      _LegendChip(code: '؟', label: 'معلق', color: Color(0xFFB45309)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (!_canEdit && _selectMode && _selectedDays.isNotEmpty) ...[
            const SizedBox(height: 8),
            Card(
              color: AppColors.primarySoft.withValues(alpha: 0.45),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'المحدد: ${_selectedDays.length} يوم',
                      style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        FilledButton.icon(
                          onPressed: () => _submitEmployeeRequest('leave'),
                          icon: const Icon(Icons.event_busy_rounded, size: 17),
                          label: const Text('طلب إجازة'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () => _submitEmployeeRequest('late'),
                          icon: const Icon(Icons.schedule_rounded, size: 17),
                          label: const Text('طلب تأخر'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _submitEmployeeRequest('swap'),
                          icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                          label: const Text('تبديل مع زميل'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Card(
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 12,
                horizontalMargin: 12,
                headingRowColor: WidgetStateProperty.all(AppColors.background),
                columns: [
                  const DataColumn(
                    label: Text('الموظف', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                  ..._dates.map(
                    (d) => DataColumn(
                      label: Text(
                        _shortDate(d),
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                      ),
                    ),
                  ),
                ],
                rows: _rows.map((row) {
                  final empId = row['id'] as int;
                  final isMyRow = myId == null || empId == myId;
                  final cells = Map<String, dynamic>.from((row['cells'] as Map?) ?? {});
                  return DataRow(
                    cells: [
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            EmployeeAvatar(
                              name: (row['full_name'] as String?) ?? 'م',
                              hexColor: (row['avatar_color'] as String?) ?? '#0F766E',
                              radius: 14,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              (row['full_name'] as String?) ?? '',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      ..._dates.map((dt) {
                        final cell = Map<String, dynamic>.from((cells[dt] as Map?) ?? {});
                        final status = (cell['status'] as String?) ?? 'none';
                        final (code, fg, bg) = _statusStyle(status);
                        final isSelected = isMyRow && _selectedDays.contains(dt);
                        return DataCell(
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: _canEdit
                                ? () => _editCell(row, dt, cell)
                                : (_selectMode && isMyRow)
                                    ? () => setState(() {
                                          if (_selectedDays.contains(dt)) {
                                            _selectedDays.remove(dt);
                                          } else {
                                            _selectedDays.add(dt);
                                          }
                                        })
                                    : null,
                            child: Container(
                              width: 36,
                              height: 30,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isSelected ? AppColors.primary : bg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isSelected ? AppColors.primary : fg.withValues(alpha: 0.25),
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              child: Text(
                                code,
                                style: TextStyle(
                                  color: isSelected ? Colors.white : fg,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
          if (_requests.isNotEmpty) ...[
            const SizedBox(height: 16),
            SectionHeader(title: 'طلبات الجدول والتبديل (${_requests.length})'),
            const SizedBox(height: 8),
            ..._requests.map((r) {
              final rType = (r['request_type'] as String?) ?? 'leave';
              final status = (r['status'] as String?) ?? 'pending_manager';
              final dates = (r['selected_dates'] as List<dynamic>? ?? []).map((e) => _shortDate(e.toString())).join('، ');
              final typeLabel = rType == 'late'
                  ? 'طلب تأخر'
                  : rType == 'swap'
                      ? 'تبديل إجازة'
                      : 'طلب إجازة';
              final statusLabel = status == 'pending_peer'
                  ? 'بانتظار الزميل'
                  : status == 'pending_manager'
                      ? 'بانتظار الإدارة'
                      : status == 'approved'
                          ? 'معتمد'
                          : 'مرفوض';
              final statusColor = status == 'approved'
                  ? AppColors.success
                  : status == 'rejected'
                      ? AppColors.danger
                      : AppColors.warning;
              final needsMyPeerAction = status == 'pending_peer' && r['target_employee_id'] == myId;
              final needsMgrAction = _canEdit && status == 'pending_manager';

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('${r['employee_name']} — $typeLabel', style: const TextStyle(fontWeight: FontWeight.w800)),
                            StatusBadge(
                              label: statusLabel,
                              color: statusColor,
                              backgroundColor: statusColor.withValues(alpha: 0.14),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          rType == 'swap'
                              ? 'مع: ${r['target_employee_name'] ?? ''} • $dates ↔ ${r['swap_date'] ?? ''}'
                              : rType == 'late'
                                  ? 'الأيام: $dates • الوقت: ${r['approved_time']?.toString().isNotEmpty == true ? r['approved_time'] : r['expected_time']}'
                                  : 'الأيام: $dates',
                          style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                        ),
                        if ((r['reason'] as String? ?? '').isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text('السبب: ${r['reason']}', style: const TextStyle(fontSize: 12.5)),
                        ],
                        if (needsMyPeerAction) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton(
                                  style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                                  onPressed: () => _respondAsPeer(r, 'approved'),
                                  child: const Text('موافقة الزميل'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _respondAsPeer(r, 'rejected'),
                                  child: const Text('رفض', style: TextStyle(color: AppColors.danger)),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (needsMgrAction) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton(
                                  style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                                  onPressed: () => _reviewAsManager(r, 'approved'),
                                  child: const Text('موافقة / تعديل'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _reviewAsManager(r, 'rejected'),
                                  child: const Text('رفض', style: TextStyle(color: AppColors.danger)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}

class _LegendChip extends StatelessWidget {
  final String code;
  final String label;
  final Color color;
  const _LegendChip({required this.code, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$code = $label',
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}
