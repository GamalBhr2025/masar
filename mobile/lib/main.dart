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
  UiSettings _uiSettings = const UiSettings();

  Future<void> _handleLogin(Employee user) async {
    setState(() => _currentUser = user);
    try {
      final settings = await _api.getUiSettings();
      if (!mounted) return;
      setState(() => _uiSettings = settings);
    } catch (_) {}
  }

  void _handleLogout() {
    _api.setToken(null);
    setState(() {
      _currentUser = null;
      _uiSettings = const UiSettings();
    });
  }

  void _handleUiSettingsChanged(UiSettings next) {
    setState(() => _uiSettings = next);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: ThemeController.activePreset,
      builder: (_, presetId, _) => MaterialApp(
        title: 'مسار — إدارة الموظفين والدعم الفني',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.forPreset(presetId),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: _currentUser == null
          ? LoginScreen(api: _api, onLoggedIn: _handleLogin)
          : LocationGuard(
              api: _api,
              currentUser: _currentUser!,
              enabled: widget.enforceLocation && _uiSettings.enforceGps,
              onLogout: _handleLogout,
              child: HomeShell(
                api: _api,
                currentUser: _currentUser!,
                uiSettings: _uiSettings,
                onUiSettingsChanged: _handleUiSettingsChanged,
                onLogout: _handleLogout,
              ),
            ),
      ),
    );
  }
}
