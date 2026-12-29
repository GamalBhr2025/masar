import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class EvaluationsScreen extends StatefulWidget {
  final MasarApiClient api;

  const EvaluationsScreen({super.key, required this.api});

  @override
  State<EvaluationsScreen> createState() => _EvaluationsScreenState();
}

class _EvaluationsScreenState extends State<EvaluationsScreen> {
  List<TechnicianEvaluation> _items = [];
  bool _loading = true;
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
      final list = await widget.api.getEvaluations();
      if (!mounted) return;
      setState(() => _items = list);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تقييم أداء الفنيين')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ErrorBanner(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(14),
                    itemCount: _items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, idx) {
                      final ev = _items[idx];
                      final color = ev.score >= 80
                          ? AppColors.success
                          : ev.score >= 60
                              ? AppColors.warning
                              : AppColors.danger;
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  EmployeeAvatar(name: ev.fullName, hexColor: ev.avatarColor, radius: 22),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(ev.fullName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                                        Text('${ev.jobTitle} • ${ev.departmentName}', style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                                      ],
                                    ),
                                  ),
                                  StatusBadge(label: '${ev.score}%', color: color, backgroundColor: color.withValues(alpha: 0.14)),
                                ],
                              ),
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: ev.score / 100.0,
                                  minHeight: 8,
                                  backgroundColor: AppColors.border,
                                  color: color,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 12,
                                runSpacing: 6,
                                children: [
                                  Text('منجزة: ${ev.completedCount}', style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w700, fontSize: 12.5)),
                                  Text('نشطة: ${ev.activeCount}', style: const TextStyle(color: AppColors.info, fontWeight: FontWeight.w700, fontSize: 12.5)),
                                  Text('التقارير: ${ev.reportCount}', style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: 12.5)),
                                  Text('مرفوضة: ${ev.rejectionCount}', style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700, fontSize: 12.5)),
                                ],
                              ),
                              if (ev.rejections.isNotEmpty) ...[
                                const Divider(height: 18),
                                const Text('أسباب الرفض المسجلة:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.danger)),
                                const SizedBox(height: 4),
                                ...ev.rejections.map(
                                  (r) => Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text('• ${r.ticketNumber}: ${r.reason}', style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
