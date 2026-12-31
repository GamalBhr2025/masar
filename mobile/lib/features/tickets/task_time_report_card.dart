import 'package:material_ui/material_ui.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';

class TaskTimeReportCard extends StatefulWidget {
  final MasarApiClient api;
  final int ticketId;

  const TaskTimeReportCard({
    super.key,
    required this.api,
    required this.ticketId,
  });

  @override
  State<TaskTimeReportCard> createState() => _TaskTimeReportCardState();
}

class _TaskTimeReportCardState extends State<TaskTimeReportCard> {
  bool _loading = true;
  Map<String, dynamic> _totals = {};
  List<Map<String, dynamic>> _visits = [];
  int _expected = 60;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await widget.api.getTicketTimeReport(widget.ticketId);
      if (!mounted) return;
      setState(() {
        _totals = Map<String, dynamic>.from((res['totals'] as Map?) ?? {});
        _visits = (res['visits'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _expected = (res['expected_minutes'] as num?)?.toInt() ?? 60;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fmt(int mins) {
    if (mins <= 0) return '0 د';
    final h = mins ~/ 60;
    final m = mins % 60;
    if (h == 0) return '$m د';
    if (m == 0) return '$h س';
    return '$h س $m د';
  }

  @override
  Widget build(BuildContext context) {
    final totalMin = (_totals['total_task_minutes'] as num?)?.toInt() ?? 0;
    final travelMin = (_totals['travel_minutes'] as num?)?.toInt() ?? 0;
    final overheadMin = (_totals['at_client_overhead_minutes'] as num?)?.toInt() ?? 0;
    final workMin = (_totals['actual_work_minutes'] as num?)?.toInt() ?? 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.timer_outlined, color: AppColors.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'تقرير الساعات المستهلكة في المهمة',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  'المتوقع: ${_fmt(_expected)}',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_loading)
              const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()))
            else ...[
              _RowBox(
                num: '1',
                title: 'إجمالي ساعات المهمة الكلي',
                sub: 'يتجدد عند كل استكمال ويُجمع تلقائياً عبر الزيارات',
                value: _fmt(totalMin),
                color: AppColors.secondary,
              ),
              const SizedBox(height: 6),
              _RowBox(
                num: '2',
                title: 'وقت الانتقال والطريق',
                sub: 'من الشركة/الموقع السابق → العميل → الموقع التالي',
                value: _fmt(travelMin),
                color: AppColors.warning,
              ),
              const SizedBox(height: 6),
              _RowBox(
                num: '3',
                title: 'الوقت عند العميل (غير العمل الفعلي)',
                sub: 'من الوصول لبدء العمل + من إنهاء العمل للمغادرة',
                value: _fmt(overheadMin),
                color: AppColors.purple,
              ),
              const SizedBox(height: 6),
              _RowBox(
                num: '4',
                title: 'وقت العمل الفعلي الصافي (الأهم)',
                sub: 'من لحظة بدء العمل الفعلي حتى الانتهاء منه',
                value: _fmt(workMin),
                color: AppColors.primary,
                highlight: true,
              ),
              if (_visits.length > 1) ...[
                const SizedBox(height: 10),
                const Text('تفصيل كل زيارة:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                const SizedBox(height: 6),
                ..._visits.map((v) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• ${v['label']}: إجمالي ${_fmt((v['total_task_minutes'] as num?)?.toInt() ?? 0)} | طريق ${_fmt((v['travel_minutes'] as num?)?.toInt() ?? 0)} | عند العميل ${_fmt((v['at_client_overhead_minutes'] as num?)?.toInt() ?? 0)} | عمل فعلي ${_fmt((v['actual_work_minutes'] as num?)?.toInt() ?? 0)}',
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                      ),
                    )),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _RowBox extends StatelessWidget {
  final String num;
  final String title;
  final String sub;
  final String value;
  final Color color;
  final bool highlight;

  const _RowBox({
    required this.num,
    required this.title,
    required this.sub,
    required this.value,
    required this.color,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: highlight ? color.withValues(alpha: 0.12) : color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: highlight ? 0.6 : 0.25)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: color,
            child: Text(num, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 12.5, fontWeight: highlight ? FontWeight.w900 : FontWeight.w700)),
                Text(sub, style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary)),
              ],
            ),
          ),
          Text(value, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: color)),
        ],
      ),
    );
  }
}
