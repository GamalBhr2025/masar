import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../map/tracking_map_screen.dart';
import '../tickets/ticket_detail_screen.dart';

class LivePresenceScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final int initialTab;
  final LivePresenceData? initialData;

  const LivePresenceScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.initialTab = 0,
    this.initialData,
  });

  @override
  State<LivePresenceScreen> createState() => _LivePresenceScreenState();
}

class _LivePresenceScreenState extends State<LivePresenceScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  LivePresenceData? _data;
  bool _loading = true;
  String? _error;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 2),
    );
    _data = widget.initialData;
    _loading = _data == null;
    _load();
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await widget.api.getLivePresence();
      if (!mounted) return;
      setState(() {
        _data = res;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted || silent) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted || silent) return;
      setState(() => _error = 'تعذر تحديث الحالة اللحظية');
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  String _formatTime(String? iso) {
    if (iso == null || iso.isEmpty) return '—';
    try {
      final dt = DateTime.parse(iso).toLocal();
      final h = dt.hour.toString().padLeft(2, '0');
      final m = dt.minute.toString().padLeft(2, '0');
      return '$h:$m';
    } catch (_) {
      return '—';
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      appBar: AppBar(
        title: const Text('الحالة اللحظية للفريق'),
        actions: [
          IconButton(
            tooltip: 'خريطة التتبع',
            icon: const Icon(Icons.map_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => TrackingMapScreen(
                    api: widget.api,
                    currentUser: widget.currentUser,
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'تحديث الآن',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _load(),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(
              icon: const Icon(Icons.business_rounded, size: 18),
              text: 'داخل الشركة (${d?.inOfficeCount ?? 0})',
            ),
            Tab(
              icon: const Icon(Icons.engineering_rounded, size: 18),
              text: 'في مهام (${d?.onTaskCount ?? 0})',
            ),
            Tab(
              icon: const Icon(Icons.directions_car_filled_rounded, size: 18),
              text: 'في طريق العودة (${d?.returningCount ?? 0})',
            ),
          ],
        ),
      ),
      body: _loading && d == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && d == null
              ? ErrorBanner(message: _error!, onRetry: _load)
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildInOfficeTab(d!),
                    _buildOnTaskTab(d),
                    _buildReturningTab(d),
                  ],
                ),
    );
  }

  Widget _buildEmpty(IconData icon, String title, String subtitle) {
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView(
        children: [
          const SizedBox(height: 110),
          Icon(icon, size: 54, color: AppColors.textMuted),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInOfficeTab(LivePresenceData d) {
    if (d.inOffice.isEmpty) {
      return _buildEmpty(
        Icons.business_outlined,
        'لا يوجد موظفون داخل الشركة حالياً',
        'سيظهر هنا كل موظف سجل الحضور اليوم ولم ينصرف وليست لديه مهمة ميدانية نشطة.',
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView.separated(
        padding: const EdgeInsets.all(14),
        itemCount: d.inOffice.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final m = d.inOffice[index];
          final isPending = m.approvalStatus == 'pending';
          final badgeColor = isPending
              ? AppColors.warning
              : (m.withinZone ? AppColors.success : AppColors.danger);
          final badgeText = isPending
              ? 'بانتظار الاعتماد'
              : (m.withinZone ? 'داخل نطاق الشركة' : 'خارج نطاق الشركة');
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  EmployeeAvatar(name: m.fullName, hexColor: m.avatarColor, radius: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                m.fullName,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                            ),
                            if (m.returnedFromField)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.infoSoft,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Text(
                                  'عاد من مهمة',
                                  style: TextStyle(color: AppColors.info, fontSize: 11, fontWeight: FontWeight.w700),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [m.jobTitle, if (m.departmentName.isNotEmpty) m.departmentName].join(' • '),
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            StatusBadge(
                              label: badgeText,
                              color: badgeColor,
                              backgroundColor: badgeColor.withValues(alpha: 0.12),
                            ),
                            StatusBadge(
                              label: 'حضور ${_formatTime(m.checkInAt)}',
                              color: AppColors.primary,
                              backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildOnTaskTab(LivePresenceData d) {
    if (d.onTask.isEmpty) {
      return _buildEmpty(
        Icons.engineering_outlined,
        'لا توجد مهام ميدانية نشطة الآن',
        'يظهر هنا كل فني في حالة بدء التحرك أو وصل للعميل أو قيد تنفيذ العمل.',
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView.separated(
        padding: const EdgeInsets.all(14),
        itemCount: d.onTask.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final m = d.onTask[index];
          final stColor = MasarLabels.fieldStatusColor(m.fieldStatus);
          return Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => TicketDetailScreen(
                      api: widget.api,
                      ticketId: m.ticketId,
                      currentUser: widget.currentUser,
                    ),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        EmployeeAvatar(name: m.fullName, hexColor: m.avatarColor, radius: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.fullName,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                              Text(
                                '${m.ticketNumber} • ${m.title}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_left_rounded, color: AppColors.textMuted),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (m.clientName.isNotEmpty || m.clientAddress.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            const Icon(Icons.location_on_outlined, size: 16, color: AppColors.textSecondary),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                [
                                  if (m.clientName.isNotEmpty) m.clientName,
                                  if (m.clientAddress.isNotEmpty) m.clientAddress,
                                ].join(' — '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        StatusBadge(
                          label: MasarLabels.fieldStatus(m.fieldStatus),
                          color: stColor,
                          backgroundColor: MasarLabels.fieldStatusBg(m.fieldStatus),
                        ),
                        StatusBadge(
                          label: 'منذ ${MasarLabels.formatMinutes(m.elapsedMinutes)}',
                          color: AppColors.info,
                          backgroundColor: AppColors.infoSoft,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildReturningTab(LivePresenceData d) {
    if (d.returning.isEmpty) {
      return _buildEmpty(
        Icons.directions_car_outlined,
        'لا يوجد فنيون في طريق العودة حالياً',
        'عندما يضغط الفني «التحرك من عند العميل» أو «في طريق العودة للشركة» سيظهر هنا مع الوقت المتبقي للوصول.',
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.warningSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.timer_outlined, color: AppColors.warning, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    d.hasGeofence
                        ? 'الحساب إلى «${d.geofenceName}» بسرعة افتراضية ${d.avgSpeedKmh} كم/س (يتحدث كل 30 ثانية)'
                        : 'لم يتم تحديد النطاق الجغرافي للشركة بعد — يتم الاعتماد على الوقت اليدوي فقط',
                    style: const TextStyle(fontSize: 12, color: AppColors.warning, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          ...d.returning.map((m) {
            final etaText = m.etaMinutes != null
                ? 'متبقي ~ ${MasarLabels.formatMinutes(m.etaMinutes!)}'
                : 'بانتظار تحديث GPS';
            final sourceText = switch (m.etaSource) {
              'gps' => 'تقدير تلقائي GPS',
              'manual' => 'وقت محدد يدوياً',
              _ => 'الموقع غير متاح',
            };
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          EmployeeAvatar(name: m.fullName, hexColor: m.avatarColor, radius: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  m.fullName,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                ),
                                Text(
                                  '${m.ticketNumber} • ${m.clientName.isNotEmpty ? m.clientName : m.title}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: m.etaMinutes != null ? AppColors.warningSoft : AppColors.surface,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              etaText,
                              style: TextStyle(
                                color: m.etaMinutes != null ? AppColors.warning : AppColors.textSecondary,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          StatusBadge(
                            label: sourceText,
                            color: AppColors.info,
                            backgroundColor: AppColors.infoSoft,
                          ),
                          if (m.distanceKm != null)
                            StatusBadge(
                              label: 'المسافة: ${m.distanceKm!.toStringAsFixed(1)} كم',
                              color: AppColors.primary,
                              backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                            ),
                          if (m.lastLocationAt != null)
                            StatusBadge(
                              label: 'آخر موقع ${_formatTime(m.lastLocationAt)}',
                              color: AppColors.textSecondary,
                              backgroundColor: AppColors.surface,
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => TicketDetailScreen(
                                      api: widget.api,
                                      ticketId: m.ticketId,
                                      currentUser: widget.currentUser,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.assignment_outlined, size: 17),
                              label: const Text('تفاصيل المهمة'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.tonalIcon(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => TrackingMapScreen(
                                      api: widget.api,
                                      currentUser: widget.currentUser,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.map_outlined, size: 17),
                              label: const Text('على الخريطة'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
