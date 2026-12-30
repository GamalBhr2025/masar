import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../tickets/ticket_detail_screen.dart';

class DashboardScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final UiSettings uiSettings;
  final ValueChanged<int> onUnreadChanged;
  final VoidCallback onOpenTickets;
  final VoidCallback onOpenAttendance;

  const DashboardScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.uiSettings = const UiSettings(),
    required this.onUnreadChanged,
    required this.onOpenTickets,
    required this.onOpenAttendance,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DashboardData? _data;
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
      final data = await widget.api.getDashboard();
      if (!mounted) return;
      widget.onUnreadChanged(data.unreadNotifications);
      setState(() => _data = data);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _data == null) {
      return ErrorBanner(message: _error!, onRetry: _load);
    }
    final d = _data!;
    final ui = widget.uiSettings;
    final activeTickets = d.openCount + d.inProgressCount + d.waitingCount;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primary, AppColors.primaryDark],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'مرحباً، ${widget.currentUser.fullName}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${widget.currentUser.jobTitle} • ${widget.currentUser.departmentName ?? "الإدارة"}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                if (ui.showDashboardSlaHeader) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _HeaderMetric(
                          label: 'الالتزام بـ SLA',
                          value: '${d.slaComplianceRate}%',
                        ),
                      ),
                      Expanded(
                        child: _HeaderMetric(
                          label: 'متوسط الاستجابة',
                          value: MasarLabels.formatMinutes(d.avgResponseMinutes),
                        ),
                      ),
                      Expanded(
                        child: _HeaderMetric(
                          label: 'متوسط الحل',
                          value: MasarLabels.formatMinutes(d.avgResolveMinutes),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (ui.showDashboardKpis) ...[
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.25,
              children: [
                KpiCard(
                  title: 'التذاكر النشطة',
                  value: '$activeTickets',
                  subtitle: '${d.criticalOpen} حرجة • ${d.unassignedCount} غير مسندة',
                  icon: Icons.confirmation_number_outlined,
                  color: AppColors.danger,
                  bgColor: AppColors.dangerSoft,
                ),
                KpiCard(
                  title: 'التذاكر المحلولة',
                  value: '${d.resolvedCount}',
                  subtitle: 'من إجمالي ${d.totalTickets} تذكرة',
                  icon: Icons.task_alt_rounded,
                  color: AppColors.success,
                  bgColor: AppColors.successSoft,
                ),
                KpiCard(
                  title: 'الحضور اليوم',
                  value: '${d.presentToday}/${d.totalEmployees}',
                  subtitle: '${d.lateToday} متأخرون اليوم',
                  icon: Icons.how_to_reg_outlined,
                  color: AppColors.info,
                  bgColor: AppColors.infoSoft,
                ),
                KpiCard(
                  title: 'طلبات الإجازة',
                  value: '${d.pendingLeaves}',
                  subtitle: 'بانتظار الاعتماد',
                  icon: Icons.event_note_outlined,
                  color: AppColors.warning,
                  bgColor: AppColors.warningSoft,
                ),
              ],
            ),
          ],
          if (ui.showDashboardSlaBar) ...[
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'مؤشر الالتزام باتفاقية مستوى الخدمة (SLA)',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: (d.slaComplianceRate / 100).clamp(0.0, 1.0),
                        minHeight: 12,
                        backgroundColor: AppColors.border,
                        color: d.slaComplianceRate >= 85
                            ? AppColors.success
                            : d.slaComplianceRate >= 65
                                ? AppColors.warning
                                : AppColors.danger,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${d.slaComplianceRate}% من التذاكر ضمن المهلة المحددة',
                          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                        ),
                        TextButton(
                          onPressed: widget.onOpenAttendance,
                          child: const Text('سجل الحضور'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (ui.showDashboardUrgentTickets) ...[
            const SizedBox(height: 20),
            SectionHeader(
              title: 'أهم التذاكر المفتوحة',
              actionLabel: 'عرض الكل',
              onAction: widget.onOpenTickets,
            ),
            const SizedBox(height: 8),
            if (d.urgentTickets.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('لا توجد تذاكر مفتوحة حالياً — عمل رائع!', textAlign: TextAlign.center),
                ),
              )
            else
              ...d.urgentTickets.map((t) {
                final priority = (t['priority'] ?? 'medium') as String;
                final status = (t['status'] ?? 'open') as String;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => TicketDetailScreen(
                              api: widget.api,
                              ticketId: t['id'] as int,
                              currentUser: widget.currentUser,
                            ),
                          ),
                        );
                        _load();
                      },
                      title: Text(
                        t['title'] as String,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              t['ticket_number'] as String,
                              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                            ),
                            StatusBadge(
                              label: MasarLabels.priority(priority),
                              color: MasarLabels.priorityColor(priority),
                              backgroundColor: MasarLabels.priorityBg(priority),
                            ),
                            StatusBadge(
                              label: MasarLabels.ticketStatus(status),
                              color: MasarLabels.ticketStatusColor(status),
                              backgroundColor: MasarLabels.ticketStatusBg(status),
                            ),
                          ],
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_left_rounded),
                    ),
                  ),
                );
              }),
          ],
          if (ui.showDashboardWorkload) ...[
            const SizedBox(height: 16),
            const SectionHeader(title: 'توزيع ضغط العمل على الفريق'),
            const SizedBox(height: 8),
            Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: d.teamWorkload.map((member) {
                  final total = member.activeTickets + member.resolvedTickets;
                  final ratio = total == 0 ? 0.0 : member.activeTickets / total;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        EmployeeAvatar(name: member.fullName, hexColor: member.avatarColor, radius: 18),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    member.fullName,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                                  ),
                                  Text(
                                    '${member.activeTickets} نشطة • ${member.resolvedTickets} محلولة',
                                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: ratio.clamp(0.0, 1.0),
                                  minHeight: 7,
                                  backgroundColor: AppColors.border,
                                  color: member.activeTickets >= 3 ? AppColors.warning : AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          ],
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _HeaderMetric extends StatelessWidget {
  final String label;
  final String value;

  const _HeaderMetric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsetsDirectional.only(end: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
