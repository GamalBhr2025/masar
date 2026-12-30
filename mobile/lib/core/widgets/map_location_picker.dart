import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import 'common_widgets.dart';

/// Optional OpenStreetMap location picker sheet returning selected LatLng.
Future<LatLng?> showMapLocationPicker(
  BuildContext context, {
  LatLng? initialPoint,
  String title = 'اختيار موقع المهمة على الخريطة',
}) {
  return showModalBottomSheet<LatLng?>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _MapPickerSheet(initialPoint: initialPoint, title: title),
  );
}

class _MapPickerSheet extends StatefulWidget {
  final LatLng? initialPoint;
  final String title;

  const _MapPickerSheet({this.initialPoint, required this.title});

  @override
  State<_MapPickerSheet> createState() => _MapPickerSheetState();
}

class _MapPickerSheetState extends State<_MapPickerSheet> {
  late LatLng _selected = widget.initialPoint ?? const LatLng(30.0444, 31.2357);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text(
              'اضغط على أي مكان في الخريطة لتحديد الموقع (اختياري).',
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 300,
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: _selected,
                    initialZoom: 13.5,
                    onTap: (_, point) => setState(() => _selected = point),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.masar.masar_app',
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: _selected,
                          width: 44,
                          height: 44,
                          child: const Icon(Icons.location_on_rounded, color: AppColors.danger, size: 40),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'الإحداثيات المختارة: ${_selected.latitude.toStringAsFixed(5)}, ${_selected.longitude.toStringAsFixed(5)}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, null),
                    child: const Text('إلغاء'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(context, _selected),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('اعتماد الموقع'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Modal route viewer showing chronological GPS checkpoints (started_trip, arrived, departed, ...)
/// on OpenStreetMap with polyline and distance-to-client credibility badge.
Future<void> showTaskRouteSheet(
  BuildContext context, {
  required Ticket ticket,
  required List<TaskLocationLog> logs,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _TaskRouteSheet(ticket: ticket, logs: logs),
  );
}

class _TaskRouteSheet extends StatelessWidget {
  final Ticket ticket;
  final List<TaskLocationLog> logs;

  const _TaskRouteSheet({required this.ticket, required this.logs});

  @override
  Widget build(BuildContext context) {
    final points = logs.map((l) => LatLng(l.lat, l.lng)).toList();
    final center = points.isNotEmpty
        ? points.last
        : (ticket.clientLat != null && ticket.clientLng != null)
            ? LatLng(ticket.clientLat!, ticket.clientLng!)
            : const LatLng(30.0444, 31.2357);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'مسار تحركات المهمة — ${ticket.ticketNumber}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 240,
                child: FlutterMap(
                  options: MapOptions(initialCenter: center, initialZoom: 13.0),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.masar.masar_app',
                    ),
                    if (points.length >= 2)
                      PolylineLayer(
                        polylines: [
                          Polyline(points: points, color: AppColors.primary, strokeWidth: 4),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        if (ticket.clientLat != null && ticket.clientLng != null)
                          Marker(
                            point: LatLng(ticket.clientLat!, ticket.clientLng!),
                            width: 44,
                            height: 44,
                            child: const Icon(Icons.flag_rounded, color: AppColors.danger, size: 34),
                          ),
                        ...logs.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final l = entry.value;
                          return Marker(
                            point: LatLng(l.lat, l.lng),
                            width: 34,
                            height: 34,
                            child: CircleAvatar(
                              backgroundColor: AppColors.primary,
                              child: Text(
                                '${idx + 1}',
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (logs.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'لا توجد نقاط تحرك مسجلة لهذه المهمة بعد. تُسجّل النقاط تلقائياً عند تغيير حالة المهمة (بدء التحرك، الوصول، بدء العمل، الإنهاء، المغادرة).',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                  textAlign: TextAlign.center,
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: logs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, idx) {
                    final l = logs[idx];
                    final d = l.distanceToClientMeters;
                    final trusted = d != null && d <= 200;
                    return Card(
                      child: ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          radius: 14,
                          backgroundColor: AppColors.primarySoft,
                          child: Text(
                            '${idx + 1}',
                            style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800, fontSize: 12),
                          ),
                        ),
                        title: Text(
                          '${MasarLabels.fieldStatus(l.eventType)} — ${l.employeeName}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                        subtitle: Text(
                          'الوقت: ${MasarLabels.formatIsoTime(l.recordedAt)} • (${l.lat.toStringAsFixed(4)}, ${l.lng.toStringAsFixed(4)})',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: d == null
                            ? null
                            : StatusBadge(
                                label: trusted ? '$d م ✓' : '$d م',
                                color: trusted ? AppColors.success : AppColors.warning,
                                backgroundColor: trusted ? AppColors.successSoft : AppColors.warningSoft,
                              ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      ),
    );
  }
}
