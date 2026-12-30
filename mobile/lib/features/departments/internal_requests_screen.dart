import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class InternalRequestsScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;

  const InternalRequestsScreen({
    super.key,
    required this.api,
    required this.currentUser,
  });

  @override
  State<InternalRequestsScreen> createState() => _InternalRequestsScreenState();
}

class _InternalRequestsScreenState extends State<InternalRequestsScreen> {
  static const String _shortageReason = 'نقص القطعة المطلوبة';
  static const List<String> _quickReasons = [
    _shortageReason,
    'عدم اختصاص القسم',
    'عدم توفر ميزانية / أولوية مؤجلة',
    'سبب آخر',
  ];

  List<InternalRequest> _requests = [];
  List<Department> _depts = [];
  List<Employee> _employees = [];
  bool _loading = true;
  bool _isDeptManager = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool get _canManageRequests => widget.currentUser.isManager || _isDeptManager;

  String _typeLabel(String type) {
    if (type == 'purchase') return 'طلب شراء';
    return MasarLabels.requestType(type);
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'fulfilled':
        return 'تم التنفيذ';
      case 'in_progress':
        return 'قيد التنفيذ';
      case 'rejected':
        return 'مرفوض';
      case 'transferred':
        return 'محوّل لقسم';
      default:
        return 'تحت المراجعة';
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'fulfilled':
        return AppColors.success;
      case 'in_progress':
        return AppColors.info;
      case 'rejected':
        return AppColors.danger;
      case 'transferred':
        return AppColors.purple;
      default:
        return AppColors.warning;
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final depts = await widget.api.getDepartments();
      final reqs = await widget.api.getInternalRequests();
      List<Employee> emps = [];
      final isMgr = widget.currentUser.isManager || depts.any((d) => d.managerId == widget.currentUser.id);
      if (isMgr) {
        try {
          emps = await widget.api.getEmployees();
        } catch (_) {
          emps = [];
        }
      }
      if (!mounted) return;
      setState(() {
        _depts = depts;
        _isDeptManager = depts.any((d) => d.managerId == widget.currentUser.id);
        _requests = reqs;
        _employees = emps.where((e) => e.role != 'client').toList();
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _isHardwareType(String type) => type == 'spare_part' || type == 'equipment';

  Future<void> _suggestPurchaseRequest(InternalRequest req) async {
    final qtyCtrl = TextEditingController(text: '1');
    final purchaseDept = _depts.firstWhere(
      (d) => d.name.contains('مشتريات') || d.name.contains('المشتريات'),
      orElse: () => _depts.first,
    );
    int toDeptId = purchaseDept.id;
    final fromDeptId = req.toDepartmentId ?? req.fromDepartmentId ?? _depts.first.id;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.shopping_cart_checkout_rounded, color: AppColors.primary),
              SizedBox(width: 8),
              Expanded(child: Text('اقتراح طلب شراء تلقائي')),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'نظراً لنقص القطعة المطلوبة في «${req.title}»، هل ترغب في إنشاء طلب شراء وإرساله لقسم المشتريات؟',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: qtyCtrl,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'الكمية المطلوبة'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: toDeptId,
                  decoration: const InputDecoration(labelText: 'إرسال إلى قسم'),
                  items: _depts.map((d) => DropdownMenuItem(value: d.id, child: Text(d.name))).toList(),
                  onChanged: (v) => setS(() => toDeptId = v ?? toDeptId),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ليس الآن')),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.add_shopping_cart_rounded, size: 17),
              label: const Text('إنشاء طلب شراء'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await widget.api.createInternalRequest({
        'title': 'طلب شراء: ${req.title}',
        'description': 'الكمية: ${qtyCtrl.text.trim().isEmpty ? "1" : qtyCtrl.text.trim()} — مرتبط بالطلب ${req.requestNumber} بسبب نقص القطعة المطلوبة.',
        'request_type': 'purchase',
        'priority': req.priority,
        'from_department_id': fromDeptId,
        'to_department_id': toDeptId,
        'parent_request_id': req.id,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إنشاء طلب الشراء وإرساله لقسم المشتريات')),
      );
      _load();
    }
  }

  Future<void> _approveAndAssignOptional(InternalRequest req) async {
    int? selectedEmpId = req.assignedTo;
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('الموافقة على ${req.requestNumber}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_employees.isNotEmpty) ...[
                  DropdownButtonFormField<int?>(
                    initialValue: selectedEmpId,
                    decoration: const InputDecoration(labelText: 'إسناد لموظف للتنفيذ (اختياري)'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('بدون إسناد الآن')),
                      ..._employees.map((e) => DropdownMenuItem<int?>(value: e.id, child: Text(e.fullName))),
                    ],
                    onChanged: (v) => setS(() => selectedEmpId = v),
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'ملاحظة للمنفّذ وصاحب الطلب (اختياري)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.success),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('موافقة وبدء المتابعة'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await widget.api.updateInternalRequestStatus(
        req.id,
        'in_progress',
        assignedTo: selectedEmpId,
        resolutionNote: noteCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            selectedEmpId != null
                ? 'تمت الموافقة وإسناد الطلب للموظف ومتابعة التنفيذ'
                : 'تمت الموافقة وبدء متابعة تنفيذ الطلب',
          ),
        ),
      );
      _load();
    }
  }

  Future<void> _markFulfilled(InternalRequest req) async {
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تأكيد تنفيذ ${req.requestNumber}'),
        content: TextField(
          controller: noteCtrl,
          maxLines: 2,
          decoration: const InputDecoration(labelText: 'ملاحظة التنفيذ (اختياري)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.success),
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.task_alt_rounded, size: 17),
            label: const Text('تم التنفيذ'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.api.updateInternalRequestStatus(
        req.id,
        'fulfilled',
        resolutionNote: noteCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تأكيد تنفيذ الطلب وإشعار المعنيين')));
      _load();
    }
  }

  Future<void> _rejectWithMandatoryReason(InternalRequest req) async {
    final ctrl = TextEditingController();
    String? errorMsg;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('رفض الطلب ${req.requestNumber}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('اختر سبب الرفض (إلزامي):', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _quickReasons.map((r) {
                    return ActionChip(
                      label: Text(r, style: const TextStyle(fontSize: 11.5)),
                      onPressed: () => setS(() {
                        ctrl.text = r;
                        errorMsg = null;
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ctrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'سبب الرفض *',
                    errorText: errorMsg,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
              onPressed: () {
                if (ctrl.text.trim().isEmpty) {
                  setS(() => errorMsg = 'يجب ذكر سبب الرفض');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('تأكيد الرفض'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final reason = ctrl.text.trim();
      await widget.api.updateInternalRequestStatus(
        req.id,
        'rejected',
        rejectionReason: reason,
        resolutionNote: reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم رفض الطلب مع تسجيل السبب')));
      await _load();
      if (_isHardwareType(req.requestType) && reason.contains('نقص')) {
        if (!mounted) return;
        await _suggestPurchaseRequest(req);
      }
    }
  }

  Future<void> _transferRequest(InternalRequest req) async {
    int? targetId = _depts.where((d) => d.id != req.toDepartmentId).firstOrNull?.id;
    final reasonCtrl = TextEditingController();
    String? errorMsg;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('تحويل الطلب ${req.requestNumber} لقسم آخر'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int?>(
                  initialValue: targetId,
                  decoration: const InputDecoration(labelText: 'القسم المستهدف'),
                  items: _depts.map((d) => DropdownMenuItem<int?>(value: d.id, child: Text(d.name))).toList(),
                  onChanged: (v) => setS(() => targetId = v),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _quickReasons.map((r) {
                    return ActionChip(
                      label: Text(r, style: const TextStyle(fontSize: 11.5)),
                      onPressed: () => setS(() {
                        reasonCtrl.text = r;
                        errorMsg = null;
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: reasonCtrl,
                  decoration: InputDecoration(labelText: 'سبب التحويل *', errorText: errorMsg),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                if (reasonCtrl.text.trim().isEmpty) {
                  setS(() => errorMsg = 'يجب ذكر سبب التحويل');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('تحويل'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && targetId != null) {
      final reason = reasonCtrl.text.trim();
      await widget.api.transferInternalRequest(req.id, targetId!, reason: reason);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحويل الطلب إلى القسم المختص')));
      await _load();
      if (_isHardwareType(req.requestType) && reason.contains('نقص')) {
        if (!mounted) return;
        await _suggestPurchaseRequest(req);
      }
    }
  }

  Future<void> _createRequest() async {
    if (_depts.isEmpty) return;
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    int fromId = widget.currentUser.departmentId ?? _depts.first.id;
    int toId = _depts.firstWhere((d) => d.id != fromId, orElse: () => _depts.first).id;
    String type = 'spare_part';

    final ok = await showModalBottomSheet<bool>(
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
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('إنشاء طلب داخلي جديد', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'عنوان الطلب *')),
                const SizedBox(height: 10),
                TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'تفاصيل الطلب')),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'نوع الطلب'),
                  items: ['spare_part', 'equipment', 'purchase', 'support', 'approval']
                      .map((t) => DropdownMenuItem(value: t, child: Text(_typeLabel(t))))
                      .toList(),
                  onChanged: (v) => setS(() => type = v ?? 'spare_part'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: fromId,
                  decoration: const InputDecoration(labelText: 'من قسم'),
                  items: _depts.map((d) => DropdownMenuItem(value: d.id, child: Text(d.name))).toList(),
                  onChanged: (v) => setS(() => fromId = v ?? fromId),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: toId,
                  decoration: const InputDecoration(labelText: 'إلى قسم'),
                  items: _depts.map((d) => DropdownMenuItem(value: d.id, child: Text(d.name))).toList(),
                  onChanged: (v) => setS(() => toId = v ?? toId),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () async {
                    if (titleCtrl.text.trim().isEmpty) return;
                    await widget.api.createInternalRequest({
                      'title': titleCtrl.text.trim(),
                      'description': descCtrl.text.trim().isEmpty ? titleCtrl.text.trim() : descCtrl.text.trim(),
                      'request_type': type,
                      'from_department_id': fromId,
                      'to_department_id': toId,
                    });
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  },
                  child: const Text('إرسال الطلب للمراجعة'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
                children: [
                  if (!_canManageRequests)
                    Card(
                      color: AppColors.infoSoft.withValues(alpha: 0.45),
                      child: const ListTile(
                        leading: Icon(Icons.privacy_tip_outlined, color: AppColors.info),
                        title: Text('سجل طلباتي الخاصة فقط', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                        subtitle: Text(
                          'يظهر لك هنا طلباتك الشخصية وأي طلب مسند إليك لتنفيذه مع مسار التنفيذ الكامل.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  if (!_canManageRequests) const SizedBox(height: 10),
                  if (_requests.isEmpty)
                    EmptyState(
                      icon: Icons.swap_horiz_rounded,
                      message: _canManageRequests
                          ? 'لا توجد طلبات داخلية للمراجعة حالياً'
                          : 'لم ترسل أي طلب داخلي بعد',
                    )
                  else
                    ..._requests.map((r) {
                      final c = _statusColor(r.status);
                      final isAssignee = r.assignedTo == widget.currentUser.id;
                      final canApprove = _canManageRequests && (r.status == 'pending' || r.status == 'transferred');
                      final canComplete = (r.status == 'in_progress') && (_canManageRequests || isAssignee);
                      final canRejectOrMove = _canManageRequests && r.status != 'fulfilled' && r.status != 'rejected';

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '${r.requestNumber} • ${_typeLabel(r.requestType)}',
                                      style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                    ),
                                    StatusBadge(
                                      label: _statusLabel(r.status),
                                      color: c,
                                      backgroundColor: c.withValues(alpha: 0.14),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(r.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                const SizedBox(height: 4),
                                Text(r.description, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                                const SizedBox(height: 6),
                                Text(
                                  'من: ${r.fromDepartmentName}  ←  إلى: ${r.toDepartmentName}',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.primaryDark),
                                ),
                                const SizedBox(height: 8),
                                _RequestTimeline(status: r.status),
                                if (r.approvedByName.isNotEmpty || r.assignedToName.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      if (r.approvedByName.isNotEmpty)
                                        Text('اعتمدها: ${r.approvedByName}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                                      if (r.assignedToName.isNotEmpty)
                                        Text('المُنفّذ: ${r.assignedToName}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.info)),
                                    ],
                                  ),
                                ],
                                if (r.rejectionReason.isNotEmpty || r.resolutionNote.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      'السبب / الملاحظة: ${r.rejectionReason.isNotEmpty ? r.rejectionReason : r.resolutionNote}',
                                      style: TextStyle(fontSize: 12, color: c, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                if (canApprove || canComplete || canRejectOrMove) ...[
                                  const Divider(height: 18),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      if (canApprove)
                                        FilledButton.icon(
                                          style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                                          onPressed: () => _approveAndAssignOptional(r),
                                          icon: const Icon(Icons.check_rounded, size: 17),
                                          label: const Text('موافقة وإسناد'),
                                        ),
                                      if (canComplete)
                                        FilledButton.icon(
                                          style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                                          onPressed: () => _markFulfilled(r),
                                          icon: const Icon(Icons.task_alt_rounded, size: 17),
                                          label: const Text('تأكيد التنفيذ'),
                                        ),
                                      if (canRejectOrMove) ...[
                                        OutlinedButton.icon(
                                          onPressed: () => _rejectWithMandatoryReason(r),
                                          icon: const Icon(Icons.close_rounded, size: 17, color: AppColors.danger),
                                          label: const Text('رفض', style: TextStyle(color: AppColors.danger)),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () => _transferRequest(r),
                                          icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                                          label: const Text('تحويل لقسم'),
                                        ),
                                      ],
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
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createRequest,
        backgroundColor: AppColors.secondary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('طلب داخلي'),
      ),
    );
  }
}

class _RequestTimeline extends StatelessWidget {
  final String status;
  const _RequestTimeline({required this.status});

  int get _step {
    switch (status) {
      case 'pending':
      case 'transferred':
        return 0;
      case 'in_progress':
        return 2;
      case 'fulfilled':
        return 3;
      default:
        return -1; // rejected
    }
  }

  @override
  Widget build(BuildContext context) {
    if (status == 'rejected') {
      return const Row(
        children: [
          Icon(Icons.cancel_rounded, size: 15, color: AppColors.danger),
          SizedBox(width: 4),
          Text('توقف المسار — تم رفض الطلب', style: TextStyle(fontSize: 11.5, color: AppColors.danger, fontWeight: FontWeight.w700)),
        ],
      );
    }
    const labels = ['تم الإنشاء', 'موافقة', 'قيد التنفيذ', 'تم التنفيذ'];
    final active = _step;
    return Row(
      children: List.generate(labels.length, (i) {
        final done = i <= active;
        return Expanded(
          child: Column(
            children: [
              Container(
                height: 4,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: done ? AppColors.success : AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                labels[i],
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: done ? FontWeight.w700 : FontWeight.w500,
                  color: done ? AppColors.success : AppColors.textMuted,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
