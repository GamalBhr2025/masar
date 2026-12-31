import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../more/more_screen.dart';
import '../attendance/attendance_screen.dart';
import '../client/client_home_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../departments/internal_requests_screen.dart';
import '../help/help_assistant_screen.dart';
import '../help/voice_command_sheet.dart';
import '../map/tracking_map_screen.dart';
import '../notifications/notifications_screen.dart';
import '../settings/theme_presets_screen.dart';
import '../tickets/tickets_screen.dart';

class HomeShell extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final UiSettings uiSettings;
  final ValueChanged<UiSettings> onUiSettingsChanged;
  final VoidCallback onLogout;

  const HomeShell({
    super.key,
    required this.api,
    required this.currentUser,
    required this.uiSettings,
    required this.onUiSettingsChanged,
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
    if (user.role == 'client') {
      return ClientHomeScreen(
        api: widget.api,
        currentUser: user,
        onLogout: widget.onLogout,
      );
    }
    final ui = widget.uiSettings;
    final hasManagementView = user.isManager || user.can('manage_tasks') || user.can('view_map');

    final titles = <String>[];
    final pages = <Widget>[];
    final destinations = <NavigationDestination>[];

    if (hasManagementView) {
      titles.add('مسار — لوحة القيادة');
      pages.add(
        DashboardScreen(
          api: widget.api,
          currentUser: user,
          uiSettings: ui,
          onUnreadChanged: _updateUnread,
          onOpenTickets: () => setState(() => _index = 1),
          onOpenAttendance: () {
            final attIdx = destinations.indexWhere((d) => d.label == 'الحضور');
            if (attIdx >= 0) setState(() => _index = attIdx);
          },
        ),
      );
      destinations.add(const NavigationDestination(
        icon: Icon(Icons.dashboard_outlined),
        selectedIcon: Icon(Icons.dashboard_rounded),
        label: 'الرئيسية',
      ));

      titles.add('المهام والطلبات الداخلية');
      pages.add(
        DefaultTabController(
          length: 2,
          child: Column(
            children: [
              const Material(
                color: Colors.white,
                child: TabBar(
                  tabs: [
                    Tab(text: 'المهام الميدانية', icon: Icon(Icons.assignment_outlined, size: 18)),
                    Tab(text: 'الطلبات الداخلية', icon: Icon(Icons.swap_horiz_rounded, size: 18)),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    TicketsScreen(api: widget.api, currentUser: user),
                    InternalRequestsScreen(api: widget.api, currentUser: user),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      destinations.add(const NavigationDestination(
        icon: Icon(Icons.assignment_outlined),
        selectedIcon: Icon(Icons.assignment_rounded),
        label: 'المهام',
      ));

      if ((user.isManager || user.can('view_map')) && ui.managerShowMap) {
        titles.add('خريطة تتبع الفنيين');
        pages.add(TrackingMapScreen(api: widget.api, currentUser: user));
        destinations.add(const NavigationDestination(
          icon: Icon(Icons.map_outlined),
          selectedIcon: Icon(Icons.map_rounded),
          label: 'الخريطة',
        ));
      }

      if (ui.managerShowAttendance) {
        titles.add('الحضور بالزون والإجازات');
        pages.add(AttendanceScreen(api: widget.api, currentUser: user, uiSettings: ui));
        destinations.add(const NavigationDestination(
          icon: Icon(Icons.my_location_rounded),
          selectedIcon: Icon(Icons.my_location_rounded),
          label: 'الحضور',
        ));
      }

      titles.add('الإدارة والأقسام والمزيد');
      pages.add(
        MoreScreen(
          api: widget.api,
          currentUser: user,
          uiSettings: ui,
          onUiSettingsChanged: widget.onUiSettingsChanged,
          onUnreadChanged: _updateUnread,
          onLogout: widget.onLogout,
        ),
      );
      destinations.add(const NavigationDestination(
        icon: Icon(Icons.apps_outlined),
        selectedIcon: Icon(Icons.apps_rounded),
        label: 'المزيد',
      ));
    } else if (user.departmentHomeScreen == 'attendance') {
      titles.add('حضور وانصراف جميع المستخدمين');
      pages.add(AttendanceScreen(api: widget.api, currentUser: user, uiSettings: ui));
      destinations.add(const NavigationDestination(
        icon: Icon(Icons.fact_check_outlined),
        selectedIcon: Icon(Icons.fact_check_rounded),
        label: 'الحضور',
      ));

      if (ui.techShowTasks) {
        titles.add('مهامي اليومية');
        pages.add(TicketsScreen(api: widget.api, currentUser: user, mineOnly: true));
        destinations.add(const NavigationDestination(
          icon: Icon(Icons.assignment_ind_outlined),
          selectedIcon: Icon(Icons.assignment_ind_rounded),
          label: 'مهامي',
        ));
      }

      titles.add('الطلبات الداخلية');
      pages.add(InternalRequestsScreen(api: widget.api, currentUser: user));
      destinations.add(const NavigationDestination(
        icon: Icon(Icons.swap_horiz_rounded),
        selectedIcon: Icon(Icons.swap_horiz_rounded),
        label: 'الطلبات',
      ));

      titles.add('حسابي وخدماتي');
      pages.add(
        MoreScreen(
          api: widget.api,
          currentUser: user,
          uiSettings: ui,
          onUiSettingsChanged: widget.onUiSettingsChanged,
          onUnreadChanged: _updateUnread,
          onLogout: widget.onLogout,
        ),
      );
      destinations.add(const NavigationDestination(
        icon: Icon(Icons.person_outline_rounded),
        selectedIcon: Icon(Icons.person_rounded),
        label: 'حسابي',
      ));
    } else {
      if (ui.techShowTasks) {
        titles.add('مهامي اليومية');
        pages.add(TicketsScreen(api: widget.api, currentUser: user, mineOnly: true));
        destinations.add(const NavigationDestination(
          icon: Icon(Icons.assignment_ind_outlined),
          selectedIcon: Icon(Icons.assignment_ind_rounded),
          label: 'مهامي',
        ));
      }

      titles.add('الطلبات الداخلية');
      pages.add(InternalRequestsScreen(api: widget.api, currentUser: user));
      destinations.add(const NavigationDestination(
        icon: Icon(Icons.swap_horiz_rounded),
        selectedIcon: Icon(Icons.swap_horiz_rounded),
        label: 'الطلبات',
      ));

      if (ui.techShowAttendance) {
        titles.add('حضوري وأوقات عملي');
        pages.add(AttendanceScreen(api: widget.api, currentUser: user, uiSettings: ui));
        destinations.add(const NavigationDestination(
          icon: Icon(Icons.access_time_rounded),
          selectedIcon: Icon(Icons.access_time_filled_rounded),
          label: 'حضوري',
        ));
      }

      titles.add('حسابي وخدماتي');
      pages.add(
        MoreScreen(
          api: widget.api,
          currentUser: user,
          uiSettings: ui,
          onUiSettingsChanged: widget.onUiSettingsChanged,
          onUnreadChanged: _updateUnread,
          onLogout: widget.onLogout,
        ),
      );
      destinations.add(const NavigationDestination(
        icon: Icon(Icons.person_outline_rounded),
        selectedIcon: Icon(Icons.person_rounded),
        label: 'حسابي',
      ));
    }

    final safeIndex = _index.clamp(0, pages.length - 1);
    final currentTitle = titles[safeIndex];
    final currentScreenKey = currentTitle.contains('لوحة القيادة')
        ? 'dashboard'
        : currentTitle.contains('المهام')
            ? 'tickets'
            : currentTitle.contains('الطلبات')
                ? 'requests'
                : currentTitle.contains('خريطة')
                    ? 'map'
                    : currentTitle.contains('الحضور') || currentTitle.contains('حضوري')
                        ? 'attendance'
                        : 'license';

    void handleNavigateScreen(String key) {
      int target = -1;
      if (key == 'dashboard') target = titles.indexWhere((t) => t.contains('لوحة القيادة'));
      if (key == 'tickets') target = titles.indexWhere((t) => t.contains('المهام') || t.contains('مهامي'));
      if (key == 'requests') target = titles.indexWhere((t) => t.contains('الطلبات'));
      if (key == 'map') target = titles.indexWhere((t) => t.contains('خريطة'));
      if (key == 'attendance' || key == 'schedule') target = titles.indexWhere((t) => t.contains('الحضور') || t.contains('حضوري'));
      if (key == 'inventory' || key == 'evaluations' || key == 'permissions' || key == 'license') {
        target = titles.length - 1; // More / Account tab
      }
      if (target >= 0 && mounted) setState(() => _index = target);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[safeIndex]),
        actions: [
          IconButton(
            tooltip: 'قوالب التصميم',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ThemePresetsScreen(api: widget.api, currentUser: user),
                ),
              );
            },
            icon: const Icon(Icons.palette_outlined),
          ),
          IconButton(
            tooltip: 'المساعد الذكي والدليل المصوّر',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => HelpAssistantScreen(
                    api: widget.api,
                    currentUser: user,
                    currentScreenKey: currentScreenKey,
                    onNavigateScreen: handleNavigateScreen,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.help_outline_rounded),
          ),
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
      floatingActionButton: FloatingActionButton.small(
        heroTag: 'masar_voice_assistant_fab',
        tooltip: 'المساعد الذكي الصوتي',
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => VoiceCommandSheet.open(
          context,
          api: widget.api,
          currentUser: user,
          currentScreenKey: currentScreenKey,
          onNavigateTab: handleNavigateScreen,
        ),
        child: const Icon(Icons.mic_rounded),
      ),
      bottomNavigationBar: destinations.length >= 2
          ? NavigationBar(
              selectedIndex: safeIndex,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: destinations,
            )
          : null,
    );
  }
}
