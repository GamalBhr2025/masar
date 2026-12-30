import 'package:material_ui/material_ui.dart';
import 'core/models/models.dart';
import 'core/services/api_client.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/location_guard.dart';
import 'features/auth/login_screen.dart';
import 'features/home/home_shell.dart';

void main() {
  runApp(const MasarApp());
}

class MasarApp extends StatefulWidget {
  final MasarApiClient? apiClient;
  final bool enforceLocation;

  const MasarApp({
    super.key,
    this.apiClient,
    this.enforceLocation = true,
  });

  @override
  State<MasarApp> createState() => _MasarAppState();
}

class _MasarAppState extends State<MasarApp> {
  late final MasarApiClient _api = widget.apiClient ?? MasarApiClient();
  Employee? _currentUser;

  void _handleLogin(Employee user) {
    setState(() => _currentUser = user);
  }

  void _handleLogout() {
    _api.setToken(null);
    setState(() => _currentUser = null);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مسار — إدارة الموظفين والدعم الفني',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: _currentUser == null
          ? LoginScreen(api: _api, onLoggedIn: _handleLogin)
          : LocationGuard(
              api: _api,
              currentUser: _currentUser!,
              enabled: widget.enforceLocation,
              onLogout: _handleLogout,
              child: HomeShell(
                api: _api,
                currentUser: _currentUser!,
                onLogout: _handleLogout,
              ),
            ),
    );
  }
}
