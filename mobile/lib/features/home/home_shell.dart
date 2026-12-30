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

  void _updateUnread(int count) {
    if (!mounted || count == _unreadCount) return;
    setState(() => _unreadCount = count);
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.currentUser;
    final hasManagementView = user.isManager || user.can('manage_tasks') || user.can('view_map');

    final List<String> titles;
    final List<Widget> pages;
    final List<NavigationDestination> destinations;

    if (hasManagementView) {
      titles = [
        'مسار — لوحة القيادة',
        'المهام والتذاكر الميدانية',
        if (user.isManager || user.can('view_map')) 'خريطة تتبع الفنيين',
        'الحضور بالزون والإجازات',
        'الإدارة والأقسام والمزيد',
      ];
      pages = [
        DashboardScreen(
          api: widget.api,
          currentUser: user,
          onUnreadChanged: _updateUnread,
          onOpenTickets: () => setState(() => _index = 1),
          onOpenAttendance: () => setState(() => _index = (user.isManager || user.can('view_map')) ? 3 : 2),
        ),
        TicketsScreen(api: widget.api, currentUser: user),
        if (user.isManager || user.can('view_map'))
          TrackingMapScreen(api: widget.api, currentUser: user),
        AttendanceScreen(api: widget.api, currentUser: user),
        MoreScreen(
          api: widget.api,
          currentUser: user,
          onUnreadChanged: _updateUnread,
          onLogout: widget.onLogout,
        ),
      ];
      destinations = [
        const NavigationDestination(
          icon: Icon(Icons.dashboard_outlined),
          selectedIcon: Icon(Icons.dashboard_rounded),
          label: 'الرئيسية',
        ),
        const NavigationDestination(
          icon: Icon(Icons.assignment_outlined),
          selectedIcon: Icon(Icons.assignment_rounded),
          label: 'المهام',
        ),
        if (user.isManager || user.can('view_map'))
          const NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map_rounded),
            label: 'الخريطة',
          ),
        const NavigationDestination(
          icon: Icon(Icons.my_location_rounded),
          selectedIcon: Icon(Icons.my_location_rounded),
          label: 'الحضور',
        ),
        const NavigationDestination(
          icon: Icon(Icons.apps_outlined),
          selectedIcon: Icon(Icons.apps_rounded),
          label: 'المزيد',
        ),
      ];
    } else {
      // Focused employee/technician workspace: ONLY their tasks, their attendance & times, and their account
      titles = [
        'مهامي اليومية',
        'حضوري وأوقات عملي',
        'حسابي وخدماتي',
      ];
      pages = [
        TicketsScreen(api: widget.api, currentUser: user, mineOnly: true),
        AttendanceScreen(api: widget.api, currentUser: user),
        MoreScreen(
          api: widget.api,
          currentUser: user,
          onUnreadChanged: _updateUnread,
          onLogout: widget.onLogout,
        ),
      ];
      destinations = const [
        NavigationDestination(
          icon: Icon(Icons.assignment_ind_outlined),
          selectedIcon: Icon(Icons.assignment_ind_rounded),
          label: 'مهامي',
        ),
        NavigationDestination(
          icon: Icon(Icons.access_time_rounded),
          selectedIcon: Icon(Icons.access_time_filled_rounded),
          label: 'حضوري',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline_rounded),
          selectedIcon: Icon(Icons.person_rounded),
          label: 'حسابي',
        ),
      ];
    }

    final safeIndex = _index.clamp(0, pages.length - 1);

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[safeIndex]),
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
              name: user.fullName,
              hexColor: user.avatarColor,
              radius: 16,
            ),
          ),
        ],
      ),
      body: IndexedStack(index: safeIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: destinations,
      ),
    );
  }
}
