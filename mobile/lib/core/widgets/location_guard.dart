import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/api_client.dart';
import '../theme/app_theme.dart';

enum _LocationBlockReason {
  checking,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  ready,
}

/// Enforces that device GPS/location services and permission remain active
/// for the entire duration the user is using Masar.
class LocationGuard extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final Widget child;
  final bool enabled;
  final VoidCallback? onLogout;

  const LocationGuard({
    super.key,
    required this.api,
    required this.currentUser,
    required this.child,
    this.enabled = true,
    this.onLogout,
  });

  @override
  State<LocationGuard> createState() => _LocationGuardState();
}

class _LocationGuardState extends State<LocationGuard> with WidgetsBindingObserver {
  _LocationBlockReason _state = _LocationBlockReason.checking;
  StreamSubscription<ServiceStatus>? _serviceSub;
  Timer? _heartbeatTimer;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    if (!widget.enabled) {
      _state = _LocationBlockReason.ready;
      return;
    }
    WidgetsBinding.instance.addObserver(this);
    _checkLocation(requestPermission: true);
    _listenToServiceStatus();
    _startHeartbeat();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _serviceSub?.cancel();
    _heartbeatTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.enabled) {
      _checkLocation(requestPermission: false);
    }
  }

  void _listenToServiceStatus() {
    try {
      _serviceSub = Geolocator.getServiceStatusStream().listen((status) {
        if (!mounted) return;
        if (status == ServiceStatus.disabled) {
          setState(() => _state = _LocationBlockReason.serviceDisabled);
        } else {
          _checkLocation(requestPermission: false);
        }
      });
    } catch (_) {
      // Unsupported platform stream; lifecycle resume + heartbeat still enforce.
    }
  }

  void _startHeartbeat() {
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 60), (_) async {
      if (!mounted || _state != _LocationBlockReason.ready) return;
      final ok = await _verifyOnly();
      if (!ok) return;
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
        await widget.api.updateEmployeeLocation(
          widget.currentUser.id,
          pos.latitude,
          pos.longitude,
        );
      } catch (_) {}
    });
  }

  Future<bool> _verifyOnly() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      if (mounted) setState(() => _state = _LocationBlockReason.serviceDisabled);
      return false;
    }
    final perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      if (mounted) setState(() => _state = _LocationBlockReason.permissionDenied);
      return false;
    }
    if (perm == LocationPermission.deniedForever) {
      if (mounted) setState(() => _state = _LocationBlockReason.permissionDeniedForever);
      return false;
    }
    return true;
  }

  Future<void> _checkLocation({required bool requestPermission}) async {
    if (_checking) return;
    _checking = true;
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        if (mounted) setState(() => _state = _LocationBlockReason.serviceDisabled);
        return;
      }

      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied && requestPermission) {
        perm = await Geolocator.requestPermission();
      }

      if (!mounted) return;
      if (perm == LocationPermission.denied) {
        setState(() => _state = _LocationBlockReason.permissionDenied);
        return;
      }
      if (perm == LocationPermission.deniedForever) {
        setState(() => _state = _LocationBlockReason.permissionDeniedForever);
        return;
      }

      setState(() => _state = _LocationBlockReason.ready);

      // Push initial live location immediately after unlocking
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
        await widget.api.updateEmployeeLocation(
          widget.currentUser.id,
          pos.latitude,
          pos.longitude,
        );
      } catch (_) {}
    } catch (_) {
      if (mounted) setState(() => _state = _LocationBlockReason.serviceDisabled);
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || _state == _LocationBlockReason.ready) {
      return widget.child;
    }

    if (_state == _LocationBlockReason.checking) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text(
                'جارٍ التحقق من تفعيل الموقع (GPS)...',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );
    }

    final isServiceOff = _state == _LocationBlockReason.serviceDisabled;
    final isDeniedForever = _state == _LocationBlockReason.permissionDeniedForever;

    final title = isServiceOff
        ? 'يجب تفعيل الموقع (GPS) للمتابعة'
        : isDeniedForever
            ? 'صلاحية الموقع مرفوضة من الإعدادات'
            : 'يجب السماح بالوصول إلى الموقع';

    final description = isServiceOff
        ? 'يفرض نظام مسار إبقاء خدمة الموقع الجغرافي (GPS) مفعّلة دائماً أثناء استخدام التطبيق لتسجيل الحضور الجغرافي ومتابعة المهام الميدانية.'
        : isDeniedForever
            ? 'لقد تم رفض صلاحية الموقع بشكل دائم. يرجى فتح إعدادات التطبيق وتفعيل صلاحية الموقع (أثناء استخدام التطبيق أو دائماً) ثم العودة.'
            : 'يرجى منح تطبيق مسار صلاحية الوصول إلى موقعك الجغرافي لاستخدام التطبيق ومتابعة المهام والحضور.';

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CircleAvatar(
                          radius: 36,
                          backgroundColor: AppColors.dangerSoft,
                          child: Icon(
                            isServiceOff ? Icons.location_off_rounded : Icons.gpp_maybe_rounded,
                            color: AppColors.danger,
                            size: 38,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          description,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.6,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 22),
                        if (isServiceOff)
                          FilledButton.icon(
                            onPressed: () async {
                              await Geolocator.openLocationSettings();
                            },
                            icon: const Icon(Icons.location_on_rounded),
                            label: const Text('فتح إعدادات الموقع (GPS)'),
                          )
                        else if (isDeniedForever)
                          FilledButton.icon(
                            onPressed: () async {
                              await Geolocator.openAppSettings();
                            },
                            icon: const Icon(Icons.settings_rounded),
                            label: const Text('فتح إعدادات التطبيق'),
                          )
                        else
                          FilledButton.icon(
                            onPressed: () => _checkLocation(requestPermission: true),
                            icon: const Icon(Icons.my_location_rounded),
                            label: const Text('السماح بتفعيل الموقع'),
                          ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () => _checkLocation(requestPermission: false),
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('إعادة التحقق'),
                        ),
                        if (widget.onLogout != null) ...[
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: widget.onLogout,
                            child: const Text(
                              'تسجيل الخروج',
                              style: TextStyle(color: AppColors.textSecondary),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
