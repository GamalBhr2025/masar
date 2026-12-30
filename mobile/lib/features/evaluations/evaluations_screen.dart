import 'package:material_ui/material_ui.dart';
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
  static const List<(String, String)> _penaltyReasons = [
    ('repeated_late', 'تأخير متكرر'),
    ('missing_report', 'عدم كتابة تقرير'),
    ('time_overrun', 'تجاوز الوقت المتوقع بدون مبرر'),
    ('unjustified_reject', 'رفض مهمة بدون عذر'),
    ('equipment_neglect', 'إهمال عهدة / أدوات'),
    ('policy_violation', 'مخالفة تعليمات العمل'),
    ('other', 'سبب آخر'),
  ];

  bool _loading = true;
  bool _isManager = false;
  String _period = 'month';
  String? _error;
  List<Map<String, dynamic>> _leaderboard = [];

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
      final res = await widget.api.getPointsLeaderboard(period: _period);
      if (!mounted) return;
      setState(() {
        _isManager = res['isManager'] == true;
        _leaderboard = (res['leaderboard'] as List<dynamic>? ?? [])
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

  Future<void> _openPenaltyDialog(Map<String, dynamic> emp) async {
    final empId = emp['id'] as int;
    String selectedCode = _penaltyReasons.first.$1;
    final ptsCtrl = TextEditingController(text: '5');
    final noteCtrl = TextEditingController();
    Map<String, dynamic>? history;
    bool checking = false;

    Future<void> checkRepeat(String code, StateSetter setS) async {
      setS(() => checking = true);
      try {
        final h = await widget.api.getPenaltyHistory(empId, reasonCode: code);
        setS(() {
          history = h;
          ptsCtrl.text = '${h['suggested_deduction'] ?? 5}';
        });
      } finally {
        setS(() => checking = false);
      }
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          if (history == null && !checking) {
            Future.microtask(() => checkRepeat(selectedCode, setS));
          }
          final prevCount = (history?['previous_count'] as int?) ?? 0;
          final nextRepeat = (history?['next_repeat_number'] as int?) ?? 1;
          final suggested = (history?['suggested_deduction'] as int?) ?? 5;

          return AlertDialog(
            title: Text('خصم نقاط (جزاء) — ${emp['full_name']}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedCode,
                    decoration: const InputDecoration(labelText: 'سبب المخالفة (إلزامي)'),
                    items: _penaltyReasons
                        .map((r) => DropdownMenuItem(value: r.$1, child: Text(r.$2)))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setS(() => selectedCode = v);
                      checkRepeat(v, setS);
                    },
                  ),
                  const SizedBox(height: 10),
                  if (checking)
                    const LinearProgressIndicator()
                  else if (prevCount > 0)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.dangerSoft,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.danger.withValues(alpha: 0.4)),
                      ),
                      child: Text(
                        '⚠️ مخالفة متكررة رقم $nextRepeat لنفس السبب!\nسبق تسجيلها $prevCount مرة. الخصم التصاعدي المقترح: −$suggested نقطة.',
                        style: const TextStyle(fontSize: 12.5, color: AppColors.danger, fontWeight: FontWeight.w700),
                      ),
                    )
                  else
                    const Text(
                      'هذه أول مخالفة مسجلة للموظف بهذا السبب (المقترح: −5 نقاط).',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: ptsCtrl,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'عدد النقاط المخصومة'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'توضيح السبب للموظف (اختياري)'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('تسجيل الجزاء'),
              ),
            ],
          );
        },
      ),
    );

    if (ok == true) {
      final label = _penaltyReasons.firstWhere((r) => r.$1 == selectedCode).$2;
      final res = await widget.api.issuePenalty(
        employeeId: empId,
        reasonCode: selectedCode,
        reasonLabel: label,
        pointsDeducted: int.tryParse(ptsCtrl.text.trim()),
        note: noteCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text((res['message'] as String?) ?? 'تم تسجيل الجزاء')),
      );
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تقييم الأداء ونظام النقاط')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('شهري'),
                  selected: _period == 'month',
                  onSelected: (_) {
                    if (_period != 'month') {
                      setState(() => _period = 'month');
                      _load();
                    }
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('سنوي'),
                  selected: _period == 'year',
                  onSelected: (_) {
                    if (_period != 'year') {
                      setState(() => _period = 'year');
                      _load();
                    }
                  },
                ),
                const Spacer(),
                Text(
                  _period == 'month' ? 'ترتيب الشهر الحالي' : 'ترتيب السنة الحالية',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? ErrorBanner(message: _error!, onRetry: _load)
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(14),
                          itemCount: _leaderboard.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (_, idx) {
                            final emp = _leaderboard[idx];
                            final pts = (emp['total_points'] as int?) ?? 0;
                            final medal = idx == 0 ? '🥇' : idx == 1 ? '🥈' : idx == 2 ? '🥉' : '#${idx + 1}';
                            final grouped = (emp['grouped_penalties'] as List<dynamic>? ?? []);
                            final ptsColor = pts >= 20
                                ? AppColors.success
                                : pts >= 0
                                    ? AppColors.primary
                                    : AppColors.danger;
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(medal, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                                        const SizedBox(width: 8),
                                        EmployeeAvatar(
                                          name: (emp['full_name'] as String?) ?? 'م',
                                          hexColor: (emp['avatar_color'] as String?) ?? '#0F766E',
                                          radius: 20,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                (emp['full_name'] as String?) ?? '',
                                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                                              ),
                                              Text(
                                                '${emp['job_title'] ?? ''} • ${emp['department_name'] ?? ''}',
                                                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                              ),
                                            ],
                                          ),
                                        ),
                                        StatusBadge(
                                          label: '$pts نقطة',
                                          color: ptsColor,
                                          backgroundColor: ptsColor.withValues(alpha: 0.14),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        _PtChip(label: 'مهام +${emp['task_points'] ?? 0}', color: AppColors.success),
                                        _PtChip(label: 'استجابة +${emp['response_points'] ?? 0}', color: AppColors.info),
                                        _PtChip(label: 'وقت متوقع +${emp['time_points'] ?? 0}', color: AppColors.primary),
                                        _PtChip(label: 'تقارير +${emp['report_points'] ?? 0}', color: AppColors.purple),
                                        _PtChip(label: 'حضور ${((emp['attendance_points'] as int?) ?? 0) >= 0 ? "+" : ""}${emp['attendance_points'] ?? 0}', color: AppColors.secondary),
                                        if (((emp['manual_penalty_points'] as int?) ?? 0) > 0)
                                          _PtChip(label: 'جزاءات −${emp['manual_penalty_points']}', color: AppColors.danger),
                                      ],
                                    ),
                                    if (grouped.isNotEmpty) ...[
                                      const Divider(height: 16),
                                      const Text('سجل المخالفات المجمّع حسب السبب:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.danger)),
                                      const SizedBox(height: 4),
                                      ...grouped.map((g) {
                                        final gm = Map<String, dynamic>.from(g as Map);
                                        return Text(
                                          '• ${gm['reason_label']} — تكرار: ${gm['count']} مرة (خصم −${gm['total_deducted']} نقطة)',
                                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                        );
                                      }),
                                    ],
                                    if (_isManager) ...[
                                      const SizedBox(height: 10),
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: OutlinedButton.icon(
                                          onPressed: () => _openPenaltyDialog(emp),
                                          icon: const Icon(Icons.gavel_rounded, size: 17, color: AppColors.danger),
                                          label: const Text('خصم نقاط (جزاء)', style: TextStyle(color: AppColors.danger)),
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
          ),
        ],
      ),
    );
  }
}

class _PtChip extends StatelessWidget {
  final String label;
  final Color color;
  const _PtChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );
  }
}
