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
  List<InternalRequest> _requests = [];
  List<Department> _depts = [];
  bool _loading = true;
  bool _isDeptManager = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool get _canManageRequests => widget.currentUser.isManager || _isDeptManager;

  String _statusLabel(String status) {
    switch (status) {
      case 'fulfilled':
        return 'موافقة';
      case 'rejected':
        return 'مرفوض';
      case 'transferred':
        return 'تحت المراجعة (محوّل)';
      default:
        return 'تحت المراجعة';
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'fulfilled':
        return AppColors.success;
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
      if (!mounted) return;
      setState(() {
        _depts = depts;
        _isDeptManager = depts.any((d) => d.managerId == widget.currentUser.id);
        _requests = reqs;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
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
                  items: ['spare_part', 'equipment', 'support', 'approval']
                      .map((t) => DropdownMenuItem(value: t, child: Text(MasarLabels.requestType(t))))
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

  Future<void> _rejectWithOptionalReason(InternalRequest req) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('رفض الطلب ${req.requestNumber}'),
        content: TextField(
          controller: ctrl,
          maxLines: 2,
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
    if (ok == true) {
      await widget.api.updateInternalRequestStatus(req.id, 'rejected', resolutionNote: ctrl.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم رفض الطلب وإشعار صاحبه')));
      _load();
    }
  }

  Future<void> _transferRequest(InternalRequest req) async {
    int? targetId = _depts.where((d) => d.id != req.toDepartmentId).firstOrNull?.id;
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('تحويل الطلب ${req.requestNumber} لقسم آخر'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int?>(
                initialValue: targetId,
                decoration: const InputDecoration(labelText: 'القسم المستهدف'),
                items: _depts.map((d) => DropdownMenuItem<int?>(value: d.id, child: Text(d.name))).toList(),
                onChanged: (v) => setS(() => targetId = v),
              ),
              const SizedBox(height: 10),
              TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'سبب التحويل (اختياري)')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تحويل')),
          ],
        ),
      ),
    );
    if (ok == true && targetId != null) {
      await widget.api.transferInternalRequest(req.id, targetId!, reason: reasonCtrl.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحويل الطلب إلى القسم المختص')));
      _load();
    }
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
                          'يظهر لك هنا سجل طلباتك الشخصية وحالتها، وسيصلك إشعار عند الموافقة أو الرفض فقط.',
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
                      final canAct = _canManageRequests && r.status != 'fulfilled' && r.status != 'rejected';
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
                                      '${r.requestNumber} • ${MasarLabels.requestType(r.requestType)}',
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
                                if (r.resolutionNote.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      'ملاحظة الإدارة: ${r.resolutionNote}',
                                      style: TextStyle(fontSize: 12, color: c, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                if (canAct) ...[
                                  const Divider(height: 18),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      FilledButton.icon(
                                        style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                                        onPressed: () async {
                                          await widget.api.updateInternalRequestStatus(r.id, 'fulfilled');
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(content: Text('تمت الموافقة وإشعار صاحب الطلب')),
                                          );
                                          _load();
                                        },
                                        icon: const Icon(Icons.check_rounded, size: 17),
                                        label: const Text('موافقة'),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: () => _rejectWithOptionalReason(r),
                                        icon: const Icon(Icons.close_rounded, size: 17, color: AppColors.danger),
                                        label: const Text('رفض', style: TextStyle(color: AppColors.danger)),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: () => _transferRequest(r),
                                        icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                                        label: const Text('تحويل لقسم'),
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
