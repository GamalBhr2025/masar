import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../tickets/ticket_detail_screen.dart';

class TrackingMapScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;

  const TrackingMapScreen({
    super.key,
    required this.api,
    required this.currentUser,
  });

  @override
  State<TrackingMapScreen> createState() => _TrackingMapScreenState();
}

class _TrackingMapScreenState extends State<TrackingMapScreen> {
  GeofenceZone? _zone;
  List<Employee> _techs = [];
  List<Ticket> _tasks = [];
  List<NearbyAlert> _alerts = [];
  bool _loading = true;
  String? _error;
  String? _selectedLabel;
  String? _selectedSub;
  int? _selectedTicketId;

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
      final data = await widget.api.getMapOverview();
      if (!mounted) return;
      setState(() {
        _zone = data['zone'] as GeofenceZone?;
        _techs = (data['technicians'] as List<dynamic>).cast<Employee>();
        _tasks = (data['tasks'] as List<dynamic>).cast<Ticket>();
        _alerts = (data['nearbyAlerts'] as List<dynamic>).cast<NearbyAlert>();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _assignNearby(NearbyAlert alert) async {
    try {
      await widget.api.transferTicket(
        alert.ticketId,
        alert.technicianId,
        reason: 'إسناد تلقائي — الأقرب للموقع (${alert.distanceKm} كم)',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم إسناد ${alert.ticketNumber} إلى ${alert.technicianName}')),
      );
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _techs.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _techs.isEmpty) {
      return ErrorBanner(message: _error!, onRetry: _load);
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (_alerts.isNotEmpty) ...[
            ..._alerts.map(
              (a) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.warningSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.near_me_rounded, color: AppColors.warning),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'مهمة قريبة من ${a.technicianName} (${a.distanceKm} كم)',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                            ),
                            Text(
                              '${a.ticketNumber} — ${a.ticketTitle}',
                              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      if (widget.currentUser.can('manage_tasks') || widget.currentUser.isManager)
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.warning,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          onPressed: () => _assignNearby(a),
                          child: const Text('إسناد سريع', style: TextStyle(fontSize: 12.5)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('خريطة تحركات الفنيين والمهام', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      IconButton(
                        tooltip: 'تحديث المواقع',
                        onPressed: _load,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 330,
                  child: InteractiveViewer(
                    minScale: 0.9,
                    maxScale: 3.0,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return _FieldMapCanvas(
                          width: constraints.maxWidth,
                          height: constraints.maxHeight,
                          zone: _zone,
                          technicians: _techs,
                          tasks: _tasks,
                          alerts: _alerts,
                          onSelectTech: (e) {
                            setState(() {
                              _selectedLabel = 'فني: ${e.fullName}';
                              _selectedSub = '${e.jobTitle} • ${e.activeTickets} مهام نشطة';
                              _selectedTicketId = null;
                            });
                          },
                          onSelectTask: (t) {
                            setState(() {
                              _selectedLabel = '${t.ticketNumber}: ${t.title}';
                              _selectedSub = '${MasarLabels.fieldStatus(t.fieldStatus)} • ${t.assigneeName ?? "غير مسندة"}';
                              _selectedTicketId = t.id;
                            });
                          },
                        );
                      },
                    ),
                  ),
                ),
                if (_selectedLabel != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    color: AppColors.primarySoft.withValues(alpha: 0.5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_selectedLabel!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                              Text(_selectedSub ?? '', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                            ],
                          ),
                        ),
                        if (_selectedTicketId != null)
                          TextButton(
                            onPressed: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => TicketDetailScreen(
                                    api: widget.api,
                                    ticketId: _selectedTicketId!,
                                    currentUser: widget.currentUser,
                                  ),
                                ),
                              );
                              _load();
                            },
                            child: const Text('فتح المهمة'),
                          ),
                      ],
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 14,
                    runSpacing: 6,
                    children: [
                      _LegendDot(color: AppColors.primary, label: 'زون الشركة'),
                      _LegendDot(color: AppColors.secondary, label: 'فني نشط'),
                      _LegendDot(color: AppColors.danger, label: 'مهمة مفتوحة / غير مسندة'),
                      _LegendDot(color: AppColors.success, label: 'مهمة منتهية'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const SectionHeader(title: 'الفنيون النشطون على الخريطة'),
          const SizedBox(height: 8),
          ..._techs.where((e) => e.role != 'admin').map(
                (t) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      leading: EmployeeAvatar(name: t.fullName, hexColor: t.avatarColor),
                      title: Text(t.fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(
                        '${t.departmentName ?? ""} • ${t.currentLat?.toStringAsFixed(4)}, ${t.currentLng?.toStringAsFixed(4)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: StatusBadge(
                        label: '${t.activeTickets} مهام',
                        color: AppColors.secondary,
                        backgroundColor: AppColors.infoSoft,
                      ),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      ],
    );
  }
}

class _FieldMapCanvas extends StatelessWidget {
  final double width;
  final double height;
  final GeofenceZone? zone;
  final List<Employee> technicians;
  final List<Ticket> tasks;
  final List<NearbyAlert> alerts;
  final ValueChanged<Employee> onSelectTech;
  final ValueChanged<Ticket> onSelectTask;

  const _FieldMapCanvas({
    required this.width,
    required this.height,
    required this.zone,
    required this.technicians,
    required this.tasks,
    required this.alerts,
    required this.onSelectTech,
    required this.onSelectTask,
  });

  @override
  Widget build(BuildContext context) {
    final lats = <double>[
      if (zone != null) zone!.lat,
      ...technicians.map((e) => e.currentLat).whereType<double>(),
      ...tasks.map((t) => t.clientLat).whereType<double>(),
    ];
    final lngs = <double>[
      if (zone != null) zone!.lng,
      ...technicians.map((e) => e.currentLng).whereType<double>(),
      ...tasks.map((t) => t.clientLng).whereType<double>(),
    ];

    final minLat = lats.isEmpty ? 30.03 : lats.reduce(math.min) - 0.006;
    final maxLat = lats.isEmpty ? 30.07 : lats.reduce(math.max) + 0.006;
    final minLng = lngs.isEmpty ? 31.22 : lngs.reduce(math.min) - 0.006;
    final maxLng = lngs.isEmpty ? 31.26 : lngs.reduce(math.max) + 0.006;

    Offset project(double lat, double lng) {
      final nx = (lng - minLng) / math.max(0.0001, maxLng - minLng);
      final ny = 1.0 - (lat - minLat) / math.max(0.0001, maxLat - minLat);
      return Offset(24 + nx * (width - 48), 24 + ny * (height - 48));
    }

    final zonePos = zone == null ? null : project(zone!.lat, zone!.lng);

    return Stack(
      children: [
        CustomPaint(
          size: Size(width, height),
          painter: _MapGridPainter(
            zoneCenter: zonePos,
            alerts: alerts,
            technicians: technicians,
            tasks: tasks,
            project: project,
          ),
        ),
        if (zonePos != null)
          Positioned(
            left: zonePos.dx - 16,
            top: zonePos.dy - 16,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
              ),
              child: const Icon(Icons.apartment_rounded, color: Colors.white, size: 17),
            ),
          ),
        ...tasks.where((t) => t.clientLat != null && t.clientLng != null).map((t) {
          final p = project(t.clientLat!, t.clientLng!);
          final done = t.status == 'resolved' || t.status == 'closed';
          final color = done ? AppColors.success : AppColors.danger;
          return Positioned(
            left: p.dx - 15,
            top: p.dy - 15,
            child: GestureDetector(
              onTap: () => onSelectTask(t),
              child: Tooltip(
                message: '${t.ticketNumber} — ${t.title}',
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white, width: 2),
                    boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                  ),
                  child: const Icon(Icons.location_on_rounded, color: Colors.white, size: 17),
                ),
              ),
            ),
          );
        }),
        ...technicians.where((e) => e.currentLat != null && e.currentLng != null && e.role != 'admin').map((e) {
          final p = project(e.currentLat!, e.currentLng!);
          return Positioned(
            left: p.dx - 17,
            top: p.dy - 17,
            child: GestureDetector(
              onTap: () => onSelectTech(e),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                    ),
                    child: EmployeeAvatar(name: e.fullName, hexColor: e.avatarColor, radius: 14),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _MapGridPainter extends CustomPainter {
  final Offset? zoneCenter;
  final List<NearbyAlert> alerts;
  final List<Employee> technicians;
  final List<Ticket> tasks;
  final Offset Function(double lat, double lng) project;

  _MapGridPainter({
    required this.zoneCenter,
    required this.alerts,
    required this.technicians,
    required this.tasks,
    required this.project,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFFEAF2F6);
    canvas.drawRect(Offset.zero & size, bg);

    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.75)
      ..strokeWidth = 1.2;
    for (double x = 0; x < size.width; x += 40) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += 40) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    if (zoneCenter != null) {
      canvas.drawCircle(
        zoneCenter!,
        42,
        Paint()..color = AppColors.primary.withValues(alpha: 0.14),
      );
      canvas.drawCircle(
        zoneCenter!,
        42,
        Paint()
          ..color = AppColors.primary.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }

    // Draw alert proximity lines
    final linePaint = Paint()
      ..color = AppColors.warning
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;
    for (final a in alerts) {
      final tech = technicians.where((e) => e.id == a.technicianId).firstOrNull;
      final task = tasks.where((t) => t.id == a.ticketId).firstOrNull;
      if (tech?.currentLat != null && task?.clientLat != null) {
        canvas.drawLine(
          project(tech!.currentLat!, tech.currentLng!),
          project(task!.clientLat!, task.clientLng!),
          linePaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MapGridPainter oldDelegate) => true;
}
