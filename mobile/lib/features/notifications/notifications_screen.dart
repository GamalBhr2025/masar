import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../auth/registration_requests_screen.dart';
import '../../core/widgets/common_widgets.dart';

class NotificationsScreen extends StatefulWidget {
  final MasarApiClient api;
  final ValueChanged<int> onUnreadChanged;

  const NotificationsScreen({
    super.key,
    required this.api,
    required this.onUnreadChanged,
  });

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotification> _items = [];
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
      final (unread, items) = await widget.api.getNotifications();
      if (!mounted) return;
      widget.onUnreadChanged(unread);
      setState(() => _items = items);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markAllRead() async {
    try {
      await widget.api.markAllNotificationsRead();
      _load();
    } catch (_) {}
  }

  Future<void> _markOne(AppNotification item) async {
    if (item.isRead) return;
    try {
      await widget.api.markNotificationRead(item.id);
      _load();
    } catch (_) {}
  }

  IconData _iconFor(String kind) => switch (kind) {
        'sla' => Icons.warning_amber_rounded,
        'ticket' => Icons.confirmation_number_outlined,
        'leave' => Icons.event_note_outlined,
        'attendance' => Icons.schedule_rounded,
        _ => Icons.notifications_outlined,
      };

  Color _colorFor(String kind) => switch (kind) {
        'sla' => AppColors.danger,
        'ticket' => AppColors.info,
        'leave' => AppColors.warning,
        'attendance' => AppColors.success,
        _ => AppColors.primary,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الإشعارات والتنبيهات'),
        actions: [
          TextButton(
            onPressed: _markAllRead,
            child: const Text('قراءة الكل'),
          ),
        ],
      ),
      body: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _items.isEmpty
              ? ErrorBanner(message: _error!, onRetry: _load)
              : _items.isEmpty
                  ? const EmptyState(
                      icon: Icons.notifications_none_rounded,
                      message: 'لا توجد إشعارات جديدة حالياً',
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final n = _items[idx];
                          final c = _colorFor(n.kind);
                          return Card(
                            color: n.isRead ? AppColors.surface : AppColors.infoSoft.withValues(alpha: 0.45),
                            child: ListTile(
                              onTap: () {
                                _markOne(n);
                                if (n.title.contains('طلب تسجيل')) {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => RegistrationRequestsScreen(api: widget.api),
                                    ),
                                  );
                                }
                              },
                              leading: CircleAvatar(
                                backgroundColor: c.withValues(alpha: 0.14),
                                child: Icon(_iconFor(n.kind), color: c, size: 20),
                              ),
                              title: Text(
                                n.title,
                                style: TextStyle(
                                  fontWeight: n.isRead ? FontWeight.w600 : FontWeight.w800,
                                  fontSize: 14.5,
                                ),
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(n.body, style: const TextStyle(fontSize: 13)),
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    MasarLabels.formatIsoTime(n.createdAt),
                                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                                  ),
                                  if (!n.isRead) ...[
                                    const SizedBox(height: 6),
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: const BoxDecoration(
                                        color: AppColors.primary,
                                        shape: BoxShape.circle,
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
