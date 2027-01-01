import 'package:material_ui/material_ui.dart';

class AppColors {
  static const primary = Color(0xFF0F766E);
  static const primaryDark = Color(0xFF115E59);
  static const primarySoft = Color(0xFFCCFBF1);
  static const secondary = Color(0xFF0369A1);
  static const background = Color(0xFFF4F7F9);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE2E8F0);
  static const textPrimary = Color(0xFF0F172A);
  static const textSecondary = Color(0xFF475569);
  static const textMuted = Color(0xFF94A3B8);

  static const success = Color(0xFF059669);
  static const successSoft = Color(0xFFD1FAE5);
  static const warning = Color(0xFFD97706);
  static const warningSoft = Color(0xFFFEF3C7);
  static const danger = Color(0xFFDC2626);
  static const dangerSoft = Color(0xFFFEE2E2);
  static const info = Color(0xFF0284C7);
  static const infoSoft = Color(0xFFE0F2FE);
  static const purple = Color(0xFF7C3AED);
  static const purpleSoft = Color(0xFFEDE9FE);
}

class AppTheme {
  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      secondary: AppColors.secondary,
      surface: AppColors.surface,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 18.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.primarySoft,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.primaryDark : AppColors.textSecondary,
          );
        }),
      ),
    );
  }

  static ThemeData forPreset(String presetId) {
    if (presetId == 'teal') return light();
    final isDark = presetId == 'dark';
    final primary = switch (presetId) {
      'blue' => const Color(0xFF1D4ED8),
      'dark' => const Color(0xFF14B8A6),
      'amber' => const Color(0xFFB45309),
      _ => AppColors.primary,
    };
    final primarySoft = switch (presetId) {
      'blue' => const Color(0xFFDBEAFE),
      'dark' => const Color(0xFF134E4A),
      'amber' => const Color(0xFFFEF3C7),
      _ => AppColors.primarySoft,
    };
    final bg = switch (presetId) {
      'blue' => const Color(0xFFF1F5F9),
      'dark' => const Color(0xFF0F172A),
      'amber' => const Color(0xFFFFFBEB),
      _ => AppColors.background,
    };
    final surface = isDark ? const Color(0xFF1E293B) : Colors.white;
    final border = isDark ? const Color(0xFF334155) : AppColors.border;
    final textPrimary = isDark ? const Color(0xFFF8FAFC) : AppColors.textPrimary;

    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      primary: primary,
      surface: surface,
      brightness: isDark ? Brightness.dark : Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(color: textPrimary, fontSize: 18.5, fontWeight: FontWeight.w700),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: primary, width: 1.5)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: primarySoft,
      ),
    );
  }
}

class ThemeController {
  ThemeController._();
  static final ValueNotifier<String> activePreset = ValueNotifier<String>('teal');

  static void setTheme(String presetId) {
    if (activePreset.value != presetId) {
      activePreset.value = presetId;
    }
  }
}

Color parseHexColor(String? hex, [Color fallback = AppColors.primary]) {
  if (hex == null || hex.isEmpty) return fallback;
  final cleaned = hex.replaceAll('#', '');
  if (cleaned.length != 6) return fallback;
  final value = int.tryParse('FF$cleaned', radix: 16);
  return value == null ? fallback : Color(value);
}

class MasarLabels {
  static String role(String role) => switch (role) {
        'admin' => 'مدير النظام',
        'supervisor' => 'مشرف دعم',
        'agent' => 'فني دعم',
        _ => role,
      };

  static Color roleColor(String role) => switch (role) {
        'admin' => AppColors.primary,
        'supervisor' => AppColors.secondary,
        _ => AppColors.purple,
      };

  static Color roleBg(String role) => switch (role) {
        'admin' => AppColors.primarySoft,
        'supervisor' => AppColors.infoSoft,
        _ => AppColors.purpleSoft,
      };

  static String ticketStatus(String status) => switch (status) {
        'open' => 'مفتوحة',
        'in_progress' => 'قيد المعالجة',
        'waiting' => 'بانتظار استكمال',
        'resolved' => 'تم الإنهاء',
        'closed' => 'مغلقة',
        _ => status,
      };

  static Color ticketStatusColor(String status) => switch (status) {
        'open' => AppColors.danger,
        'in_progress' => AppColors.info,
        'waiting' => AppColors.purple,
        'resolved' => AppColors.success,
        'closed' => AppColors.textSecondary,
        _ => AppColors.textSecondary,
      };

  static Color ticketStatusBg(String status) => switch (status) {
        'open' => AppColors.dangerSoft,
        'in_progress' => AppColors.infoSoft,
        'waiting' => AppColors.purpleSoft,
        'resolved' => AppColors.successSoft,
        _ => const Color(0xFFE2E8F0),
      };

  static const fieldStatusOrder = [
    'assigned',
    'accepted',
    'started_trip',
    'arrived',
    'work_started',
    'paused_later',
    'completed',
    'departed',
    'returning_to_company',
    'returned_to_company',
  ];

  static String fieldStatus(String fs) => switch (fs) {
        'assigned' => 'بانتظار القبول',
        'accepted' => 'تم قبول المهمة',
        'rejected' => 'مرفوضة',
        'started_trip' => 'بدء المهمة والتحرك',
        'arrived' => 'تم الوصول للعميل',
        'work_started' => 'تم بدء العمل',
        'paused_later' => 'استكمال لاحقاً',
        'completed' => 'تم إنهاء العمل',
        'departed' => 'التحرك من عند العميل',
        'returning_to_company' => 'في طريق العودة للشركة',
        'returned_to_company' => 'تم الوصول للشركة',
        _ => fs,
      };

  static Color fieldStatusColor(String fs) => switch (fs) {
        'rejected' => AppColors.danger,
        'assigned' => AppColors.warning,
        'accepted' => AppColors.info,
        'started_trip' => AppColors.secondary,
        'arrived' => AppColors.purple,
        'work_started' => AppColors.primary,
        'paused_later' => AppColors.warning,
        'completed' => AppColors.success,
        'departed' => AppColors.warning,
        'returning_to_company' => AppColors.warning,
        'returned_to_company' => AppColors.success,
        _ => AppColors.textSecondary,
      };

  static Color fieldStatusBg(String fs) => fieldStatusColor(fs).withValues(alpha: 0.13);

  static String priority(String p) => switch (p) {
        'critical' => 'حرجة',
        'high' => 'عالية',
        'medium' => 'متوسطة',
        'low' => 'منخفضة',
        _ => p,
      };

  static Color priorityColor(String p) => switch (p) {
        'critical' => AppColors.danger,
        'high' => AppColors.warning,
        'medium' => AppColors.info,
        'low' => AppColors.success,
        _ => AppColors.textSecondary,
      };

  static Color priorityBg(String p) => switch (p) {
        'critical' => AppColors.dangerSoft,
        'high' => AppColors.warningSoft,
        'medium' => AppColors.infoSoft,
        'low' => AppColors.successSoft,
        _ => const Color(0xFFE2E8F0),
      };

  static String slaState(String s) => switch (s) {
        'breached' => 'تجاوز SLA',
        'at_risk' => 'قريب الانتهاء',
        _ => 'ضمن SLA',
      };

  static Color slaColor(String s) => switch (s) {
        'breached' => AppColors.danger,
        'at_risk' => AppColors.warning,
        _ => AppColors.success,
      };

  static String leaveType(String t) => switch (t) {
        'annual' => 'إجازة سنوية',
        'sick' => 'إجازة مرضية',
        'emergency' => 'إجازة عارضة',
        'permission' => 'إذن ساعي',
        _ => t,
      };

  static String leaveStatus(String s) => switch (s) {
        'approved' => 'معتمدة',
        'rejected' => 'مرفوضة',
        _ => 'قيد المراجعة',
      };

  static String attendanceStatus(String s) => switch (s) {
        'present' => 'حاضر',
        'late' => 'متأخر',
        'leave' => 'في إجازة',
        'absent' => 'غائب',
        _ => s,
      };

  static String employeeStatus(String s) => switch (s) {
        'active' => 'نشط',
        'on_leave' => 'في إجازة',
        'inactive' => 'موقوف',
        _ => s,
      };

  static String requestType(String t) => switch (t) {
        'spare_part' => 'قطعة غيار',
        'equipment' => 'معدات وأجهزة',
        'support' => 'دعم فني داخلي',
        'approval' => 'طلب اعتماد',
        _ => 'طلب داخلي',
      };

  static String requestStatus(String s) => switch (s) {
        'pending' => 'قيد الانتظار',
        'in_progress' => 'جارٍ التنفيذ',
        'transferred' => 'محوّل لقسم آخر',
        'fulfilled' => 'تم التنفيذ',
        'rejected' => 'مرفوض',
        _ => s,
      };

  static Color requestStatusColor(String s) => switch (s) {
        'fulfilled' => AppColors.success,
        'rejected' => AppColors.danger,
        'transferred' => AppColors.purple,
        'in_progress' => AppColors.info,
        _ => AppColors.warning,
      };

  static String formatIsoTime(String? iso) {
    if (iso == null || iso.isEmpty) return '--:--';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String formatMinutes(int minutes) {
    if (minutes < 60) return '$minutes د';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (m == 0) return '$h س';
    return '$h س $m د';
  }
}
