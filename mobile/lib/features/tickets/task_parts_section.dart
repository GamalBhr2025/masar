import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class TaskPartsSection extends StatefulWidget {
  final MasarApiClient api;
  final int ticketId;
  final Employee currentUser;
  final List<Employee> employees;

  const TaskPartsSection({
    super.key,
    required this.api,
    required this.ticketId,
    required this.currentUser,
    this.employees = const [],
  });

  @override
  State<TaskPartsSection> createState() => _TaskPartsSectionState();
}

class _TaskPartsSectionState extends State<TaskPartsSection> {
  bool _loading = true;
  List<Map<String, dynamic>> _parts = [];
  Map<String, dynamic> _summary = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await widget.api.getTicketParts(widget.ticketId);
      if (!mounted) return;
      setState(() {
        _parts = (res['parts'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _summary = Map<String, dynamic>.from((res['summary'] as Map?) ?? {});
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _dispatchDialog() async {
    List<Map<String, dynamic>> invItems = [];
    try {
      final invRes = await widget.api.getInventory();
      invItems = (invRes['items'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .where((e) => ((e['quantity'] as num?)?.toInt() ?? 0) > 0)
          .toList();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'), backgroundColor: AppColors.danger));
      return;
    }

    if (!mounted) return;
    if (invItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا توجد قطع متوفرة برصيد في المخزون حالياً')),
      );
      return;
    }

    int selectedItemId = (invItems.first['id'] as num).toInt();
    int? assignedTo; // null = shared for all technicians
    final qtyCtrl = TextEditingController(text: '1');
    final noteCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('صرف قطعة غيار للمهمة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: selectedItemId,
                  decoration: const InputDecoration(labelText: 'القطعة من المخزون *'),
                  items: invItems
                      .map((it) => DropdownMenuItem<int>(
                            value: (it['id'] as num).toInt(),
                            child: Text('${it['name']} (متاح: ${it['quantity']})', overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) => setDlg(() => selectedItemId = v ?? selectedItemId),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int?>(
                  initialValue: assignedTo,
                  decoration: const InputDecoration(labelText: 'لمن تُصرف؟'),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('مشتركة لجميع الفنيين في المهمة')),
                    ...widget.employees
                        .where((e) => e.role != 'client')
                        .map((e) => DropdownMenuItem<int?>(value: e.id, child: Text('عهدة: ${e.fullName}'))),
                  ],
                  onChanged: (v) => setDlg(() => assignedTo = v),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: qtyCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'الكمية المصروفة *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('صرف للمهمة')),
          ],
        ),
      ),
    );

    if (ok == true) {
      final qty = int.tryParse(qtyCtrl.text.trim()) ?? 0;
      try {
        final res = await widget.api.dispatchTicketPart(
          widget.ticketId,
          inventoryItemId: selectedItemId,
          dispatchedQty: qty,
          assignedTo: assignedTo,
          note: noteCtrl.text.trim(),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text((res['message'] as String?) ?? 'تم الصرف'), backgroundColor: AppColors.success),
        );
        _load();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'), backgroundColor: AppColors.danger));
      }
    }
  }

  Future<void> _recordUsageDialog() async {
    final isMgr = widget.currentUser.isManager;
    final editable = _parts.where((p) {
      if (p['return_approved'] == true) return false;
      if (isMgr) return true;
      return p['assigned_to'] == null || p['assigned_to'] == widget.currentUser.id;
    }).toList();

    if (editable.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا توجد قطع مفتوحة متاحة لتسجيل استخدامك عليها')),
      );
      return;
    }

    final ctrls = {
      for (final p in editable)
        (p['id'] as num).toInt(): TextEditingController(text: '${p['used_qty'] ?? 0}'),
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل قطع الغيار المستخدمة'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: editable.map((p) {
              final pid = (p['id'] as num).toInt();
              final disp = (p['dispatched_qty'] as num).toInt();
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  controller: ctrls[pid],
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: '${p['item_name']} (المنصرف: $disp)',
                    helperText: 'الباقي سيُسجّل تلقائياً كراجع للمخزن',
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ المستخدم')),
        ],
      ),
    );

    if (ok == true) {
      final usages = editable.map((p) {
        final pid = (p['id'] as num).toInt();
        final used = int.tryParse(ctrls[pid]!.text.trim()) ?? 0;
        return {'part_id': pid, 'used_qty': used};
      }).toList();
      try {
        final res = await widget.api.recordTicketPartsUsage(widget.ticketId, usages: usages);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text((res['message'] as String?) ?? 'تم الحفظ'), backgroundColor: AppColors.success),
        );
        _load();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'), backgroundColor: AppColors.danger));
      }
    }
  }

  Future<void> _approveReturn() async {
    try {
      final res = await widget.api.approveTicketPartsReturn(widget.ticketId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text((res['message'] as String?) ?? 'تم الاعتماد'), backgroundColor: AppColors.success),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'), backgroundColor: AppColors.danger));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMgr = widget.currentUser.isManager;
    final totalDisp = (_summary['total_dispatched'] as num?)?.toInt() ?? 0;
    final totalUsed = (_summary['total_used'] as num?)?.toInt() ?? 0;
    final totalRet = (_summary['total_returned'] as num?)?.toInt() ?? 0;
    final hasPending = _parts.any((p) => p['return_approved'] != true);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.build_circle_outlined, color: AppColors.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'قطع الغيار (المنصرف / المستخدم / الراجع)',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
                ),
                if (isMgr)
                  TextButton.icon(
                    onPressed: _dispatchDialog,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('صرف قطعة'),
                  ),
              ],
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_parts.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'لم تُصرف قطع غيار لهذه المهمة بعد.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                ),
              )
            else ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  _TotalChip(label: 'منصرف', value: '$totalDisp', color: AppColors.secondary),
                  const SizedBox(width: 6),
                  _TotalChip(label: 'مستخدم', value: '$totalUsed', color: AppColors.primary),
                  const SizedBox(width: 6),
                  _TotalChip(label: 'راجع', value: '$totalRet', color: AppColors.warning),
                ],
              ),
              const SizedBox(height: 10),
              ..._parts.map((p) {
                final disp = (p['dispatched_qty'] as num).toInt();
                final used = (p['used_qty'] as num).toInt();
                final ret = (p['returned_qty'] as num?)?.toInt() ?? (disp - used);
                final approved = p['return_approved'] == true;
                final who = p['assigned_to'] == null ? 'مشتركة لجميع الفنيين' : 'عهدة: ${p['assigned_name'] ?? ''}';
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text('${p['item_name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
                          StatusBadge(
                            label: approved ? 'تمت المطابقة' : 'مفتوحة',
                            color: approved ? AppColors.success : AppColors.warning,
                            backgroundColor: approved ? AppColors.successSoft : AppColors.warningSoft,
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(who, style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                      const SizedBox(height: 4),
                      Text(
                        'منصرف: $disp  |  مستخدم: $used  |  راجع: $ret',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primaryDark),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (hasPending)
                    OutlinedButton.icon(
                      onPressed: _recordUsageDialog,
                      icon: const Icon(Icons.edit_note_rounded, size: 18),
                      label: const Text('تسجيل المستخدم في التقرير'),
                    ),
                  if (isMgr && hasPending)
                    FilledButton.icon(
                      onPressed: _approveReturn,
                      icon: const Icon(Icons.assignment_return_outlined, size: 18),
                      label: const Text('اعتماد وإرجاع المتبقي للمخزون'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TotalChip extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _TotalChip({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: color)),
            Text(label, style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}
