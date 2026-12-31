import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/services/location_service.dart';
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
  final MapController _mapController = MapController();
  GeofenceZone? _zone;
  List<Employee> _techs = [];
  List<Ticket> _tasks = [];
  List<NearbyAlert> _alerts = [];
  LocationResult? _myGps;
  bool _loading = true;
  bool _locating = false;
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

  Future<void> _fetchAndShareGps() async {
    setState(() => _locating = true);
    try {
      final pos = await LocationService.getCurrentPosition();
      await widget.api.updateEmployeeLocation(widget.currentUser.id, pos.lat, pos.lng);
      if (!mounted) return;
      setState(() => _myGps = pos);
      _mapController.move(LatLng(pos.lat, pos.lng), 15.0);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم تحديث موقعك عبر GPS (${pos.lat.toStringAsFixed(4)}, ${pos.lng.toStringAsFixed(4)})',
          ),
        ),
      );
      _load();
    } on LocationException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.danger, content: Text(e.message)),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.danger, content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _locating = false);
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

    final initialCenter = _myGps != null
        ? LatLng(_myGps!.lat, _myGps!.lng)
        : _zone != null
            ? LatLng(_zone!.lat, _zone!.lng)
            : const LatLng(30.0444, 31.2357);

    final proximityLines = <Polyline>[];
    for (final a in _alerts) {
      final tech = _techs.where((e) => e.id == a.technicianId).firstOrNull;
      final task = _tasks.where((t) => t.id == a.ticketId).firstOrNull;
      if (tech?.currentLat != null && task?.clientLat != null) {
        proximityLines.add(
          Polyline(
            points: [
              LatLng(tech!.currentLat!, tech.currentLng!),
              LatLng(task!.clientLat!, task.clientLng!),
            ],
            strokeWidth: 3.5,
            color: AppColors.warning,
          ),
        );
      }
    }

    final markers = <Marker>[
      if (_zone != null)
        Marker(
          point: LatLng(_zone!.lat, _zone!.lng),
          width: 44,
          height: 44,
          child: GestureDetector(
            onTap: () {
              setState(() {
                _selectedLabel = 'النطاق الجغرافي للشركة: ${_zone!.name}';
                _selectedSub = 'نصف القطر المسموح للحضور: ${_zone!.radiusMeters} متر';
                _selectedTicketId = null;
              });
            },
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 5)],
              ),
              child: const Icon(Icons.apartment_rounded, color: Colors.white, size: 22),
            ),
          ),
        ),
      if (_myGps != null)
        Marker(
          point: LatLng(_myGps!.lat, _myGps!.lng),
          width: 30,
          height: 30,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.blueAccent,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6)],
            ),
            child: const Icon(Icons.my_location_rounded, color: Colors.white, size: 15),
          ),
        ),
      ..._tasks.where((t) => t.clientLat != null && t.clientLng != null).map((t) {
        final done = t.status == 'resolved' || t.status == 'closed';
        return Marker(
          point: LatLng(t.clientLat!, t.clientLng!),
          width: 36,
          height: 36,
          child: GestureDetector(
            onTap: () {
              setState(() {
                _selectedLabel = '${t.ticketNumber}: ${t.title}';
                _selectedSub =
                    '${MasarLabels.fieldStatus(t.fieldStatus)} • ${t.assigneeName ?? "غير مسندة"}';
                _selectedTicketId = t.id;
              });
            },
            child: Container(
              decoration: BoxDecoration(
                color: done ? AppColors.success : AppColors.danger,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 5)],
              ),
              child: const Icon(Icons.location_on_rounded, color: Colors.white, size: 20),
            ),
          ),
        );
      }),
      ..._techs.where((e) => e.currentLat != null && e.currentLng != null && e.role != 'admin').map((e) {
        return Marker(
          point: LatLng(e.currentLat!, e.currentLng!),
          width: 40,
          height: 40,
          child: GestureDetector(
            onTap: () {
              setState(() {
                _selectedLabel = 'فني: ${e.fullName}';
                _selectedSub = '${e.jobTitle} • ${e.activeTickets} مهام نشطة';
                _selectedTicketId = null;
              });
            },
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 5)],
              ),
              child: EmployeeAvatar(name: e.fullName, hexColor: e.avatarColor, radius: 16),
            ),
          ),
        );
      }),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (_alerts.isNotEmpty) ...[
            if (widget.currentUser.isManager)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final msg = await widget.api.scanNearby(radiusKm: 3);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                    },
                    icon: const Icon(Icons.notifications_active_outlined, size: 18),
                    label: const Text('إرسال تنبيهات القرب للمديرين (شامل الإجازات)'),
                  ),
                ),
              ),
            ..._alerts.map(
              (a) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: a.availabilityStatus == 'on_leave' ? AppColors.purpleSoft : AppColors.warningSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: (a.availabilityStatus == 'on_leave' ? AppColors.purple : AppColors.warning)
                          .withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.near_me_rounded,
                        color: a.availabilityStatus == 'on_leave' ? AppColors.purple : AppColors.warning,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'قريب من ${a.technicianName} (${a.distanceKm} كم)',
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                                ),
                                StatusBadge(
                                  label: a.availabilityLabel,
                                  color: a.availabilityStatus == 'on_leave'
                                      ? AppColors.purple
                                      : (a.availabilityStatus == 'busy' ? AppColors.warning : AppColors.success),
                                  backgroundColor: a.availabilityStatus == 'on_leave'
                                      ? AppColors.purpleSoft
                                      : (a.availabilityStatus == 'busy' ? AppColors.warningSoft : AppColors.successSoft),
                                ),
                              ],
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
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'خريطة تحركات الفنيين (OpenStreetMap)',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                        ),
                      ),
                      IconButton(
                        tooltip: 'تحديد موقعي بـ GPS',
                        onPressed: _locating ? null : _fetchAndShareGps,
                        icon: _locating
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.my_location_rounded, color: AppColors.primary),
                      ),
                      IconButton(
                        tooltip: 'تحديث المواقع',
                        onPressed: _load,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 360,
                  child: Stack(
                    children: [
                      FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: initialCenter,
                          initialZoom: 13.5,
                          minZoom: 5,
                          maxZoom: 18,
                        ),
                        children: [
                          TileLayer(
                            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'com.masar.masar_app',
                          ),
                          if (_zone != null)
                            CircleLayer(
                              circles: [
                                CircleMarker(
                                  point: LatLng(_zone!.lat, _zone!.lng),
                                  radius: _zone!.radiusMeters.toDouble(),
                                  useRadiusInMeter: true,
                                  color: AppColors.primary.withValues(alpha: 0.16),
                                  borderColor: AppColors.primary,
                                  borderStrokeWidth: 2,
                                ),
                              ],
                            ),
                          if (proximityLines.isNotEmpty) PolylineLayer(polylines: proximityLines),
                          MarkerLayer(markers: markers),
                        ],
                      ),
                      Positioned(
                        left: 10,
                        bottom: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            '© OpenStreetMap',
                            style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
                          ),
                        ),
                      ),
                    ],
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
                      _LegendDot(color: AppColors.primary, label: 'النطاق الجغرافي للشركة'),
                      _LegendDot(color: Colors.blueAccent, label: 'موقعي GPS'),
                      _LegendDot(color: AppColors.danger, label: 'مهمة مفتوحة'),
                      _LegendDot(color: AppColors.success, label: 'مهمة منتهية'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _locating ? null : _fetchAndShareGps,
            icon: const Icon(Icons.gps_fixed_rounded),
            label: Text(_locating ? 'جارٍ التقاط إشارة GPS...' : 'تحديث ومشاركة موقعي الفعلي (GPS)'),
          ),
          const SizedBox(height: 16),
          const SectionHeader(title: 'الفنيون النشطون على الخريطة'),
          const SizedBox(height: 8),
          ..._techs.where((e) => e.role != 'admin').map(
                (t) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      onTap: () {
                        if (t.currentLat != null && t.currentLng != null) {
                          _mapController.move(LatLng(t.currentLat!, t.currentLng!), 15.0);
                        }
                      },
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
