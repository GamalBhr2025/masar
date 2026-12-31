import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class MonitorScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;

  const MonitorScreen({
    super.key,
    required this.api,
    required this.currentUser,
  });

  @override
  State<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends State<MonitorScreen> {
  bool _loading = true;
  String _filter = 'all'; // all, overdue, unassigned, critical
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _reports = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await widget.api.getMonitorOverview();
      if (!mounted) return;
      setState(() {
        _summary = Map<String, dynamic>.from((res['summary'] as Map?) ?? {});
        _orders = (res['orders'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _reports = (res['reports'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: AppColors.danger),
      );
    }
  }

  Future<void> _sendReportDialog(Map<String, dynamic> order) async {
    final summaryCtrl = TextEditingController();
    String severity = 'warning';
    String category = 'delay';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('تقرير مراقبة — ${order['ticket_number'] ?? ''}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: severity,
                  decoration: const InputDecoration(labelText: 'درجة الأهمية'),
                  items: const [
                    DropdownMenuItem(value: 'normal', child: Text('مراجعة عادية')),
                    DropdownMenuItem(value: 'warning', child: Text('تنبيه متابعة')),
                    DropdownMenuItem(value: 'urgent', child: Text('عاجل للمديرين')),
                  ],
                  onChanged: (v) => setDlg(() => severity = v ?? 'warning'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'التصنيف'),
                  items: const [
                    DropdownMenuItem(value: 'delay', child: Text('تأخر في التنفيذ')),
                    DropdownMenuItem(value: 'quality', child: Text('ملاحظة جودة')),
                    DropdownMenuItem(value: 'client', child: Text('شكوى / طلب عميل')),
                    DropdownMenuItem(value: 'missing_info', child: Text('نقص بيانات')),
                  ],
                  onChanged: (v) => setDlg(() => category = v ?? 'delay'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: summaryCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'تفاصيل التقرير / التنبيه للمديرين *'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.send_rounded, size: 17),
              label: const Text('إرسال للمديرين'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && summaryCtrl.text.trim().isNotEmpty) {
      try {
        final res = await widget.api.createMonitorReport(
          ticketId: (order['id'] as num).toInt(),
          severity: severity,
          category: category,
          summary: summaryCtrl.text.trim(),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text((res['message'] as String?) ?? 'تم إرسال تقرير المراقبة للمديرين'),
            backgroundColor: AppColors.success,
          ),
        );
        _load();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  List<Map<String, dynamic>> get _filteredOrders {
    if (_filter == 'overdue') return _orders.where((o) => o['is_overdue'] == true).toList();
    if (_filter == 'unassigned') return _orders.where((o) => o['is_unassigned'] == true).toList();
    if (_filter == 'critical') return _orders.where((o) => o['priority'] == 'critical').toList();
    return _orders;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('مراقب الطلبات والجودة'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  Row(
                    children: [
                      _MiniStat(label: 'الإجمالي', value: '${_summary['total'] ?? _orders.length}', color: AppColors.primary),
                      const SizedBox(width: 8),
                      _MiniStat(label: 'متأخرة', value: '${_summary['overdue'] ?? 0}', color: AppColors.danger),
                      const SizedBox(width: 8),
                      _MiniStat(label: 'غير مسندة', value: '${_summary['unassigned'] ?? 0}', color: AppColors.warning),
                      const SizedBox(width: 8),
                      _MiniStat(label: 'التقارير', value: '${_summary['reports_count'] ?? _reports.length}', color: AppColors.secondary),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final f in [
                          ('all', 'الكل'),
                          ('overdue', 'متأخرة'),
                          ('unassigned', 'بدون فني'),
                          ('critical', 'حرجة'),
                        ]) ...[
                          FilterChip(
                            label: Text(f.$2),
                            selected: _filter == f.$1,
                            onSelected: (_) => setState(() => _filter = f.$1),
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_filteredOrders.isEmpty)
                    const EmptyState(icon: Icons.verified_outlined, message: 'لا توجد طلبات ضمن هذا الفلتر')
                  else
                    ..._filteredOrders.map(
                      (o) => Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${o['ticket_number'] ?? ''} • ${o['requester_name'] ?? ''}',
                                      style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                    ),
                                  ),
                                  if (o['is_overdue'] == true)
                                    const StatusBadge(label: 'متأخرة', color: AppColors.danger, backgroundColor: AppColors.dangerSoft)
                                  else if (o['is_unassigned'] == true)
                                    const StatusBadge(label: 'غير مسندة', color: AppColors.warning, backgroundColor: AppColors.warningSoft)
                                  else
                                    StatusBadge(
                                      label: MasarLabels.fieldStatus((o['field_status'] ?? 'assigned') as String),
                                      color: AppColors.primary,
                                      backgroundColor: AppColors.primarySoft,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text('${o['title'] ?? ''}', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              Text(
                                'الفني: ${o['assignee_name'] ?? 'غير معين'} • القسم: ${o['department_name'] ?? '—'}',
                                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                              ),
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: OutlinedButton.icon(
                                  onPressed: () => _sendReportDialog(o),
                                  icon: const Icon(Icons.flag_outlined, size: 17),
                                  label: const Text('إرسال تقرير / تنبيه للمديرين'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (_reports.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Text('أحدث تقارير المراقبة المرسلة للمديرين', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    ..._reports.take(10).map(
                          (r) => Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: r['severity'] == 'urgent' ? AppColors.dangerSoft : AppColors.warningSoft,
                                child: Icon(
                                  Icons.report_outlined,
                                  color: r['severity'] == 'urgent' ? AppColors.danger : AppColors.warning,
                                ),
                              ),
                              title: Text('${r['ticket_number'] ?? ''} — ${r['summary'] ?? ''}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                              subtitle: Text('بواسطة: ${r['reporter_name'] ?? ''}', style: const TextStyle(fontSize: 11.5)),
                            ),
                          ),
                        ),
                  ],
                ],
              ),
            ),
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
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: Column(
            children: [
              Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: color)),
              Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}
