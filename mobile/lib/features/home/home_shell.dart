import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/widgets/common_widgets.dart';
import '../attendance/attendance_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../map/tracking_map_screen.dart';
import '../more/more_screen.dart';
import '../notifications/notifications_screen.dart';
import '../tickets/tickets_screen.dart';

class HomeShell extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final VoidCallback onLogout;

  const HomeShell({
    super.key,
    required this.api,
    required this.currentUser,
    required this.onLogout,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  int _unreadCount = 0;

  static const _titles = [
    'مسار — لوحة القيادة',
    'المهام والتذاكر الميدانية',
    'خريطة تتبع الفنيين',
    'الحضور بالزون والإجازات',
    'الإدارة والأقسام والمزيد',
  ];

  void _updateUnread(int count) {
    if (!mounted || count == _unreadCount) return;
    setState(() => _unreadCount = count);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardScreen(
        api: widget.api,
        currentUser: widget.currentUser,
        onUnreadChanged: _updateUnread,
        onOpenTickets: () => setState(() => _index = 1),
        onOpenAttendance: () => setState(() => _index = 3),
      ),
      TicketsScreen(api: widget.api, currentUser: widget.currentUser),
      TrackingMapScreen(api: widget.api, currentUser: widget.currentUser),
      AttendanceScreen(api: widget.api, currentUser: widget.currentUser),
      MoreScreen(
        api: widget.api,
        currentUser: widget.currentUser,
        onUnreadChanged: _updateUnread,
        onLogout: widget.onLogout,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
        actions: [
          IconButton(
            tooltip: 'الإشعارات',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => NotificationsScreen(
                    api: widget.api,
                    onUnreadChanged: _updateUnread,
                  ),
                ),
              );
            },
            icon: Badge(
              isLabelVisible: _unreadCount > 0,
              label: Text('$_unreadCount'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 10),
            child: EmployeeAvatar(
              name: widget.currentUser.fullName,
              hexColor: widget.currentUser.avatarColor,
              radius: 16,
            ),
          ),
        ],
      ),
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded),
            label: 'الرئيسية',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment_rounded),
            label: 'المهام',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map_rounded),
            label: 'الخريطة',
          ),
          NavigationDestination(
            icon: Icon(Icons.my_location_rounded),
            selectedIcon: Icon(Icons.my_location_rounded),
            label: 'الحضور',
          ),
          NavigationDestination(
            icon: Icon(Icons.apps_outlined),
            selectedIcon: Icon(Icons.apps_rounded),
            label: 'المزيد',
          ),
        ],
      ),
    );
  }
}
