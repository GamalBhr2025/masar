import 'package:material_ui/material_ui.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class ScheduleGridTab extends StatefulWidget {
  final MasarApiClient api;

  const ScheduleGridTab({super.key, required this.api});

  @override
  State<ScheduleGridTab> createState() => _ScheduleGridTabState();
}

class _ScheduleGridTabState extends State<ScheduleGridTab> {
  bool _loading = true;
  bool _canEdit = false;
  List<String> _dates = [];
  List<Map<String, dynamic>> _rows = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.getAttendanceSchedule(days: 7);
      if (!mounted) return;
      setState(() {
        _canEdit = data['canEdit'] == true;
        _dates = (data['dates'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
        _rows = (data['rows'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  (String, Color, Color) _cellVisual(String status) {
    switch (status) {
      case 'present':
        return ('ح', AppColors.success, AppColors.successSoft);
      case 'late':
        return ('ت', AppColors.warning, AppColors.warningSoft);
      case 'absent':
        return ('غ', AppColors.danger, AppColors.dangerSoft);
      case 'leave':
        return ('إ', AppColors.purple, AppColors.purpleSoft);
      case 'pending_leave':
        return ('؟', AppColors.info, AppColors.infoSoft);
      default:
        return ('—', AppColors.textMuted, AppColors.background);
    }
  }

  Future<void> _editCell(Map<String, dynamic> row, String date, String currentStatus, String currentNote) async {
    if (!_canEdit) return;
    String nextStatus = ['present', 'late', 'absent', 'leave'].contains(currentStatus) ? currentStatus : 'present';
    final noteCtrl = TextEditingController(text: currentNote);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('تعديل ${row['full_name']} — $date'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ('present', 'حاضر'),
                  ('late', 'متأخر'),
                  ('absent', 'غائب'),
                  ('leave', 'إجازة'),
                ].map((pair) {
                  return ChoiceChip(
                    label: Text(pair.$2),
                    selected: nextStatus == pair.$1,
                    onSelected: (_) => setS(() => nextStatus = pair.$1),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ التعديل')),
          ],
        ),
      ),
    );

    if (ok == true) {
      final msg = await widget.api.updateScheduleCell(
        employeeId: row['id'] as int,
        workDate: date,
        status: nextStatus,
        note: noteCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorBanner(message: _error!, onRetry: _load);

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
                  Text(
                    _canEdit
                        ? 'جدول الحضور والإجازات (اضغط على أي يوم لتعديله)'
                        : 'جدول الحضور والإجازات المشترك',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: const [
                      StatusBadge(label: 'ح = حاضر', color: AppColors.success, backgroundColor: AppColors.successSoft),
                      StatusBadge(label: 'ت = متأخر', color: AppColors.warning, backgroundColor: AppColors.warningSoft),
                      StatusBadge(label: 'غ = غائب', color: AppColors.danger, backgroundColor: AppColors.dangerSoft),
                      StatusBadge(label: 'إ = إجازة', color: AppColors.purple, backgroundColor: AppColors.purpleSoft),
                      StatusBadge(label: '؟ = إجازة معلقة', color: AppColors.info, backgroundColor: AppColors.infoSoft),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const SizedBox(
                          width: 128,
                          child: Text('الموظف', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                        ),
                        ..._dates.map((d) => SizedBox(
                              width: 58,
                              child: Text(
                                d.length >= 10 ? d.substring(5) : d,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5, color: AppColors.textSecondary),
                              ),
                            )),
                      ],
                    ),
                    const Divider(height: 14),
                    ..._rows.map((row) {
                      final cells = (row['cells'] as Map<String, dynamic>?) ?? {};
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 128,
                              child: Text(
                                '${row['full_name'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                              ),
                            ),
                            ..._dates.map((dt) {
                              final c = (cells[dt] as Map<String, dynamic>?) ?? {};
                              final status = (c['status'] ?? 'none').toString();
                              final note = (c['note'] ?? '').toString();
                              final (label, fg, bg) = _cellVisual(status);
                              return SizedBox(
                                width: 58,
                                child: Center(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: _canEdit ? () => _editCell(row, dt, status, note) : null,
                                    child: Container(
                                      width: 44,
                                      height: 32,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: bg,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: fg.withValues(alpha: 0.3)),
                                      ),
                                      child: Text(
                                        label,
                                        style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 13),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
