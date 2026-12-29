import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class TicketDetailScreen extends StatefulWidget {
  final MasarApiClient api;
  final int ticketId;
  final Employee currentUser;

  const TicketDetailScreen({
    super.key,
    required this.api,
    required this.ticketId,
    required this.currentUser,
  });

  @override
  State<TicketDetailScreen> createState() => _TicketDetailScreenState();
}

class _TicketDetailScreenState extends State<TicketDetailScreen> {
  Ticket? _ticket;
  List<TicketNote> _notes = [];
  List<TaskReport> _reports = [];
  List<TaskRejection> _rejections = [];
  List<Employee> _employees = [];
  bool _loading = true;
  bool _sending = false;
  bool _isInternal = true;
  String? _error;
  final _noteCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (ticket, notes, reports, rejs) = await widget.api.getTicketDetail(widget.ticketId);
      final emps = await widget.api.getEmployees();
      if (!mounted) return;
      setState(() {
        _ticket = ticket;
        _notes = notes;
        _reports = reports;
        _rejections = rejs;
        _employees = emps;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setFieldStatus(String status, {String reason = ''}) async {
    try {
      final updated = await widget.api.updateFieldStatus(
        widget.ticketId,
        status,
        rejectionReason: reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('حالة المهمة: ${MasarLabels.fieldStatus(status)}')),
      );
      setState(() => _ticket = updated);
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _showRejectDialog() async {
    final ctrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رفض المهمة وذكر السبب'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'اكتب سبب الرفض (يظهر للمشرف ويدخل في التقييم)...',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('تأكيد الرفض'),
          ),
        ],
      ),
    );
    if (reason != null && reason.isNotEmpty) {
      _setFieldStatus('rejected', reason: reason);
    }
  }

  Future<void> _showTransferDialog() async {
    int? targetId = _employees.where((e) => e.id != _ticket?.assigneeId && e.role != 'admin').firstOrNull?.id;
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('تحويل المهمة لفني آخر'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int?>(
                initialValue: targetId,
                decoration: const InputDecoration(labelText: 'اختر الفني الجديد'),
                items: _employees
                    .where((e) => e.role != 'admin')
                    .map((e) => DropdownMenuItem<int?>(value: e.id, child: Text(e.fullName)))
                    .toList(),
                onChanged: (v) => setS(() => targetId = v),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(labelText: 'سبب التحويل'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تحويل'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && targetId != null) {
      final updated = await widget.api.transferTicket(widget.ticketId, targetId!, reason: reasonCtrl.text.trim());
      if (!mounted) return;
      setState(() => _ticket = updated);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحويل المهمة بنجاح')));
    }
  }

  Future<void> _showAssistantsDialog() async {
    final selected = Set<int>.from(_ticket?.assistantIds ?? []);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('إرسال فنيين مساعدين'),
          content: SizedBox(
            width: 300,
            child: ListView(
              shrinkWrap: true,
              children: _employees.where((e) => e.id != _ticket?.assigneeId && e.role != 'admin').map((e) {
                return CheckboxListTile(
                  value: selected.contains(e.id),
                  title: Text(e.fullName),
                  subtitle: Text(e.jobTitle, style: const TextStyle(fontSize: 12)),
                  onChanged: (v) => setS(() {
                    if (v == true) {
                      selected.add(e.id);
                    } else {
                      selected.remove(e.id);
                    }
                  }),
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ المساعدين')),
          ],
        ),
      ),
    );
    if (ok == true) {
      final updated = await widget.api.updateAssistants(widget.ticketId, selected.toList());
      if (!mounted) return;
      setState(() => _ticket = updated);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث الفنيين المساعدين')));
    }
  }

  Future<void> _showReportSheet() async {
    final summaryCtrl = TextEditingController();
    final partsCtrl = TextEditingController();
    final recCtrl = TextEditingController();
    final durCtrl = TextEditingController(text: '45');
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
              const Text('إعداد تقرير المهمة الميداني', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(
                controller: summaryCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'ملخص الأعمال المنفذة *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: partsCtrl,
                decoration: const InputDecoration(labelText: 'قطع الغيار المستخدمة'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: recCtrl,
                decoration: const InputDecoration(labelText: 'توصيات للزيارة القادمة'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: durCtrl,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'مدة العمل (بالدقائق)'),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () async {
                  if (summaryCtrl.text.trim().isEmpty) return;
                  await widget.api.addTaskReport(widget.ticketId, {
                    'summary': summaryCtrl.text.trim(),
                    'parts_used': partsCtrl.text.trim(),
                    'recommendations': recCtrl.text.trim(),
                    'duration_minutes': int.tryParse(durCtrl.text) ?? 0,
                    'client_status': 'مكتمل',
                  });
                  if (ctx.mounted) Navigator.pop(ctx, true);
                },
                child: const Text('حفظ وإرسال التقرير للمشرف'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved == true) _load();
  }

  Future<void> _sendNote() async {
    final text = _noteCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      final note = await widget.api.addTicketNote(widget.ticketId, text, isInternal: _isInternal);
      if (!mounted) return;
      _noteCtrl.clear();
      setState(() => _notes = [..._notes, note]);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _ticket;
    final canManage = widget.currentUser.can('manage_tasks') || widget.currentUser.isManager;

    return Scaffold(
      appBar: AppBar(
        title: Text(t == null ? 'تفاصيل المهمة' : t.ticketNumber),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: _loading && t == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && t == null
              ? ErrorBanner(message: _error!, onRetry: _load)
              : Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(14),
                        children: [
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      StatusBadge(
                                        label: MasarLabels.priority(t!.priority),
                                        color: MasarLabels.priorityColor(t.priority),
                                        backgroundColor: MasarLabels.priorityBg(t.priority),
                                      ),
                                      StatusBadge(
                                        label: MasarLabels.fieldStatus(t.fieldStatus),
                                        color: MasarLabels.fieldStatusColor(t.fieldStatus),
                                        backgroundColor: MasarLabels.fieldStatusBg(t.fieldStatus),
                                      ),
                                      StatusBadge(
                                        label: MasarLabels.slaState(t.slaState),
                                        color: MasarLabels.slaColor(t.slaState),
                                        backgroundColor: MasarLabels.slaColor(t.slaState).withValues(alpha: 0.12),
                                        icon: Icons.timer_outlined,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(t.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 6),
                                  Text(t.description, style: const TextStyle(fontSize: 14, color: AppColors.textSecondary, height: 1.5)),
                                  const Divider(height: 22),
                                  _InfoRow(label: 'مقدّم الطلب', value: t.requesterName),
                                  if (t.clientAddress.isNotEmpty) _InfoRow(label: 'العنوان', value: t.clientAddress),
                                  _InfoRow(label: 'مشرف المهمة', value: t.supervisorName ?? 'غير محدد'),
                                  _InfoRow(label: 'الفني الأساسي', value: t.assigneeName ?? 'غير مسندة'),
                                  if (t.assistants.isNotEmpty)
                                    _InfoRow(
                                      label: 'فنيون مساعدون',
                                      value: t.assistants.map((a) => a.fullName).join('، '),
                                    ),
                                  if (t.rejectionReason.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: AppColors.dangerSoft,
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          'آخر سبب رفض: ${t.rejectionReason}',
                                          style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600, fontSize: 13),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('حالة العمل الميداني للمهمة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton.icon(
                                          style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                                          onPressed: () => _setFieldStatus('accepted'),
                                          icon: const Icon(Icons.check_rounded, size: 18),
                                          label: const Text('قبول المهمة'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: _showRejectDialog,
                                          icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.danger),
                                          label: const Text('رفض بسبب', style: TextStyle(color: AppColors.danger)),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      'started_trip',
                                      'arrived',
                                      'work_started',
                                      'paused_later',
                                      'completed',
                                      'departed',
                                    ].map((st) {
                                      final active = t.fieldStatus == st;
                                      return ChoiceChip(
                                        label: Text(MasarLabels.fieldStatus(st)),
                                        selected: active,
                                        onSelected: (_) => _setFieldStatus(st),
                                      );
                                    }).toList(),
                                  ),
                                  if (canManage) ...[
                                    const Divider(height: 22),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        OutlinedButton.icon(
                                          onPressed: _showTransferDialog,
                                          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                                          label: const Text('تحويل لفني آخر'),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: _showAssistantsDialog,
                                          icon: const Icon(Icons.group_add_outlined, size: 18),
                                          label: const Text('إرسال فني مساعد'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          SectionHeader(
                            title: 'تقارير المهمة (${_reports.length})',
                            actionLabel: 'إضافة تقرير',
                            onAction: _showReportSheet,
                          ),
                          const SizedBox(height: 6),
                          if (_reports.isEmpty)
                            const Card(
                              child: Padding(
                                padding: EdgeInsets.all(14),
                                child: Text('لم يتم رفع تقرير لهذه المهمة بعد.', style: TextStyle(color: AppColors.textSecondary)),
                              ),
                            )
                          else
                            ..._reports.map(
                              (r) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(r.authorName, style: const TextStyle(fontWeight: FontWeight.w700)),
                                            StatusBadge(
                                              label: '${r.durationMinutes} د',
                                              color: AppColors.primary,
                                              backgroundColor: AppColors.primarySoft,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(r.summary),
                                        if (r.partsUsed.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(top: 4),
                                            child: Text('القطع المستخدمة: ${r.partsUsed}', style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (_rejections.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            const SectionHeader(title: 'سجل أسباب الرفض (للمشرف والتقييم)'),
                            const SizedBox(height: 6),
                            ..._rejections.map(
                              (rj) => Card(
                                color: AppColors.dangerSoft.withValues(alpha: 0.45),
                                child: ListTile(
                                  leading: const Icon(Icons.report_problem_outlined, color: AppColors.danger),
                                  title: Text(rj.employeeName, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  subtitle: Text(rj.reason),
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          SectionHeader(title: 'الملاحظات (${_notes.length})'),
                          const SizedBox(height: 6),
                          ..._notes.map(
                            (n) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: n.isInternal ? const Color(0xFFFFFBEB) : AppColors.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: n.isInternal ? const Color(0xFFFDE68A) : AppColors.border),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        EmployeeAvatar(name: n.authorName, hexColor: n.authorColor, radius: 13),
                                        const SizedBox(width: 8),
                                        Expanded(child: Text(n.authorName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                                        if (n.isInternal)
                                          const StatusBadge(
                                            label: 'داخلية',
                                            color: AppColors.warning,
                                            backgroundColor: AppColors.warningSoft,
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(n.content),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                      decoration: const BoxDecoration(
                        color: AppColors.surface,
                        border: Border(top: BorderSide(color: AppColors.border)),
                      ),
                      child: SafeArea(
                        top: false,
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _noteCtrl,
                                decoration: InputDecoration(
                                  hintText: _isInternal ? 'ملاحظة داخلية للفريق...' : 'تحديث عام...',
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'تبديل داخلية/عامة',
                              onPressed: () => setState(() => _isInternal = !_isInternal),
                              icon: Icon(
                                _isInternal ? Icons.lock_rounded : Icons.public_rounded,
                                color: _isInternal ? AppColors.warning : AppColors.info,
                              ),
                            ),
                            IconButton.filled(
                              onPressed: _sending ? null : _sendNote,
                              icon: const Icon(Icons.send_rounded),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(width: 112, child: Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 13))),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5))),
        ],
      ),
    );
  }
}
