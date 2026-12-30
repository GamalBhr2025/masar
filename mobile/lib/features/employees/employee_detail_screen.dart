import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../permissions/permissions_screen.dart';
import '../tickets/ticket_detail_screen.dart';

class EmployeeDetailScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee employee;
  final Employee currentUser;
  final List<Department> departments;
  final List<Shift> shifts;
  final bool isDepartmentManager;

  const EmployeeDetailScreen({
    super.key,
    required this.api,
    required this.employee,
    required this.currentUser,
    required this.departments,
    required this.shifts,
    this.isDepartmentManager = false,
  });

  @override
  State<EmployeeDetailScreen> createState() => _EmployeeDetailScreenState();
}

class _EmployeeDetailScreenState extends State<EmployeeDetailScreen> {
  late Employee _employee = widget.employee;
  List<Ticket> _tickets = [];
  List<AttendanceRecord> _attendance = [];
  TechnicianEvaluation? _evaluation;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final allTickets = await widget.api.getTickets();
      final mine = allTickets
          .where((t) => t.assigneeId == _employee.id || t.assistantIds.contains(_employee.id))
          .toList();
      final att = await widget.api.getEmployeeAttendance(_employee.id);
      TechnicianEvaluation? ev;
      if (widget.currentUser.can('view_evaluations') || widget.currentUser.isManager) {
        try {
          final evals = await widget.api.getEvaluations();
          ev = evals.where((e) => e.id == _employee.id).firstOrNull;
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _tickets = mine;
        _attendance = att;
        _evaluation = ev;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editEmployee() async {
    final nameCtrl = TextEditingController(text: _employee.fullName);
    final titleCtrl = TextEditingController(text: _employee.jobTitle);
    final phoneCtrl = TextEditingController(text: _employee.phone);
    String role = _employee.role;
    String status = _employee.status;
    int? deptId = _employee.departmentId;
    int? shiftId = _employee.shiftId;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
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
                const Text('تعديل بيانات الموظف', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'الاسم الكامل')),
                const SizedBox(height: 10),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'المسمى الوظيفي')),
                const SizedBox(height: 10),
                TextField(controller: phoneCtrl, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رقم الجوال')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: status,
                        decoration: const InputDecoration(labelText: 'الحالة'),
                        items: const [
                          DropdownMenuItem(value: 'active', child: Text('نشط')),
                          DropdownMenuItem(value: 'on_leave', child: Text('في إجازة')),
                          DropdownMenuItem(value: 'inactive', child: Text('موقوف')),
                        ],
                        onChanged: (v) => setS(() => status = v ?? status),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: role,
                        decoration: const InputDecoration(labelText: 'الدور'),
                        items: [
                          const DropdownMenuItem(value: 'agent', child: Text('فني دعم')),
                          const DropdownMenuItem(value: 'supervisor', child: Text('مشرف دعم')),
                          if (widget.currentUser.role == 'admin')
                            const DropdownMenuItem(value: 'admin', child: Text('مدير النظام')),
                        ],
                        onChanged: (v) => setS(() => role = v ?? role),
                      ),
                    ),
                  ],
                ),
                if (widget.departments.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    initialValue: deptId,
                    decoration: const InputDecoration(labelText: 'القسم'),
                    items: widget.departments
                        .map((d) => DropdownMenuItem<int?>(value: d.id, child: Text(d.name)))
                        .toList(),
                    onChanged: (v) => setS(() => deptId = v),
                  ),
                ],
                if (widget.shifts.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    initialValue: shiftId,
                    decoration: const InputDecoration(labelText: 'الوردية'),
                    items: widget.shifts
                        .map((s) => DropdownMenuItem<int?>(value: s.id, child: Text('${s.name} (${s.startTime}–${s.endTime})')))
                        .toList(),
                    onChanged: (v) => setS(() => shiftId = v),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () async {
                    final updated = await widget.api.updateEmployee(_employee.id, {
                      'full_name': nameCtrl.text.trim(),
                      'job_title': titleCtrl.text.trim(),
                      'phone': phoneCtrl.text.trim(),
                      'role': role,
                      'status': status,
                      'department_id': deptId,
                      'shift_id': shiftId,
                    });
                    if (mounted) setState(() => _employee = updated);
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  },
                  child: const Text('حفظ التغييرات'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث بيانات الموظف')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = _employee;
    final canEdit = widget.currentUser.can('manage_employees') || widget.currentUser.isManager;
    final canPerms = widget.currentUser.can('manage_permissions');

    return Scaffold(
      appBar: AppBar(
        title: Text(e.fullName),
        actions: [
          if (canEdit)
            IconButton(
              tooltip: 'تعديل البيانات',
              onPressed: _editEmployee,
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              EmployeeAvatar(name: e.fullName, hexColor: e.avatarColor, radius: 28),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(e.fullName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                                    const SizedBox(height: 3),
                                    Text('${e.jobTitle} • ${e.departmentName ?? "بدون قسم"}', style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        StatusBadge(label: MasarLabels.role(e.role), color: MasarLabels.roleColor(e.role), backgroundColor: MasarLabels.roleBg(e.role)),
                                        if (widget.isDepartmentManager)
                                          const StatusBadge(label: 'مدير قسم', color: AppColors.warning, backgroundColor: AppColors.warningSoft, icon: Icons.star_rounded),
                                        StatusBadge(
                                          label: MasarLabels.employeeStatus(e.status),
                                          color: e.status == 'active' ? AppColors.success : AppColors.danger,
                                          backgroundColor: e.status == 'active' ? AppColors.successSoft : AppColors.dangerSoft,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 22),
                          _RowItem(icon: Icons.badge_outlined, label: 'الكود الوظيفي', value: e.employeeCode),
                          _RowItem(icon: Icons.email_outlined, label: 'البريد', value: e.email),
                          if (e.phone.isNotEmpty) _RowItem(icon: Icons.phone_outlined, label: 'الجوال', value: e.phone),
                          _RowItem(icon: Icons.schedule_rounded, label: 'الوردية', value: '${e.shiftName ?? "صباحية"} (${e.shiftStartTime ?? "08:30"} – ${e.shiftEndTime ?? "16:30"})'),
                          if (e.currentLat != null && e.currentLng != null)
                            _RowItem(icon: Icons.location_on_outlined, label: 'آخر موقع GPS', value: '${e.currentLat!.toStringAsFixed(4)}, ${e.currentLng!.toStringAsFixed(4)}'),
                          if (canPerms || canEdit) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (canPerms)
                                  FilledButton.icon(
                                    onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => PermissionsScreen(
                                          api: widget.api,
                                          currentUser: widget.currentUser,
                                          initialEmployeeId: e.id,
                                        ),
                                      ),
                                    ),
                                    icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
                                    label: const Text('صلاحيات الموظف'),
                                  ),
                                if (canEdit)
                                  OutlinedButton.icon(
                                    onPressed: _editEmployee,
                                    icon: const Icon(Icons.edit_outlined, size: 18),
                                    label: const Text('تعديل البيانات'),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (_evaluation != null) ...[
                    const SizedBox(height: 14),
                    const SectionHeader(title: 'التقييم وأسباب الرفض'),
                    const SizedBox(height: 6),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('درجة الأداء', style: TextStyle(fontWeight: FontWeight.w700)),
                                StatusBadge(
                                  label: '${_evaluation!.score}%',
                                  color: _evaluation!.score >= 80 ? AppColors.success : AppColors.warning,
                                  backgroundColor: _evaluation!.score >= 80 ? AppColors.successSoft : AppColors.warningSoft,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 12,
                              children: [
                                Text('منجزة: ${_evaluation!.completedCount}', style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w600, fontSize: 12.5)),
                                Text('نشطة: ${_evaluation!.activeCount}', style: const TextStyle(color: AppColors.info, fontWeight: FontWeight.w600, fontSize: 12.5)),
                                Text('تقارير: ${_evaluation!.reportCount}', style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600, fontSize: 12.5)),
                                Text('مرفوضة: ${_evaluation!.rejectionCount}', style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600, fontSize: 12.5)),
                              ],
                            ),
                            if (_evaluation!.rejections.isNotEmpty) ...[
                              const Divider(height: 16),
                              ..._evaluation!.rejections.map(
                                (r) => Text('• ${r.ticketNumber}: ${r.reason}', style: const TextStyle(fontSize: 12.5, color: AppColors.danger)),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  SectionHeader(title: 'المهام المسندة (${_tickets.length})'),
                  const SizedBox(height: 6),
                  if (_tickets.isEmpty)
                    const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('لا توجد مهام مسندة حالياً', style: TextStyle(color: AppColors.textSecondary))))
                  else
                    ..._tickets.map(
                      (t) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => TicketDetailScreen(api: widget.api, ticketId: t.id, currentUser: widget.currentUser),
                              ),
                            ),
                            title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                            subtitle: Text('${t.ticketNumber} • ${MasarLabels.fieldStatus(t.fieldStatus)}', style: const TextStyle(fontSize: 12)),
                            trailing: const Icon(Icons.chevron_left_rounded),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                  SectionHeader(title: 'سجل الحضور وأوقات العمل (${_attendance.length})'),
                  const SizedBox(height: 6),
                  if (_attendance.isEmpty)
                    const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('لا توجد سجلات حضور مسجلة بعد', style: TextStyle(color: AppColors.textSecondary))))
                  else
                    ..._attendance.map(
                      (a) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            leading: const Icon(Icons.calendar_today_outlined, color: AppColors.primary, size: 20),
                            title: Text(a.workDate, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                            subtitle: Text(
                              'حضور: ${MasarLabels.formatIsoTime(a.checkIn)}  •  انصراف: ${MasarLabels.formatIsoTime(a.checkOut)}${a.distanceMeters != null ? "  •  (${a.distanceMeters}م)" : ""}',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                            trailing: StatusBadge(
                              label: MasarLabels.attendanceStatus(a.status),
                              color: a.status == 'present' ? AppColors.success : AppColors.warning,
                              backgroundColor: a.status == 'present' ? AppColors.successSoft : AppColors.warningSoft,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _RowItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _RowItem({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppColors.textMuted),
          const SizedBox(width: 8),
          SizedBox(width: 92, child: Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 13))),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5))),
        ],
      ),
    );
  }
}
