import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../departments/departments_screen.dart';
import '../employees/employees_screen.dart';
import '../evaluations/evaluations_screen.dart';
import '../help/help_assistant_screen.dart';
import '../inventory/inventory_screen.dart';
import '../monitor/monitor_screen.dart';
import '../notifications/notifications_screen.dart';
import '../permissions/permissions_screen.dart';
import '../auth/password_reset_requests_screen.dart';
import '../auth/registration_requests_screen.dart';
import '../settings/attendance_rules_screen.dart';
import '../settings/license_screen.dart';
import '../settings/owner_control_screen.dart';
import '../settings/storage_backup_screen.dart';
import '../settings/theme_presets_screen.dart';
import '../settings/ui_settings_screen.dart';
import '../sticker/sticker_screen.dart';

class MoreScreen extends StatelessWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final UiSettings uiSettings;
  final ValueChanged<UiSettings> onUiSettingsChanged;
  final ValueChanged<int> onUnreadChanged;
  final VoidCallback onLogout;

  const MoreScreen({
    super.key,
    required this.api,
    required this.currentUser,
    required this.uiSettings,
    required this.onUiSettingsChanged,
    required this.onUnreadChanged,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final isMgr = currentUser.isManager;
    final isAdmin = currentUser.role == 'admin';
    final canApproveRegs = currentUser.isOwner || currentUser.permissions['approve_registrations'] == true;
    final canManageZone = currentUser.isOwner || currentUser.can('manage_geofence');
    final canDepts = (isMgr || currentUser.can('manage_departments')) && uiSettings.managerShowDepartments;
    final canRequests = isMgr
        ? uiSettings.managerShowRequests
        : (uiSettings.techShowRequests && currentUser.can('manage_internal_requests'));
    final canPerms = currentUser.can('manage_permissions');
    final canEvals = (isMgr || currentUser.can('view_evaluations')) && uiSettings.managerShowEvaluations;
    final canEmps = (isMgr || currentUser.can('manage_employees')) && uiSettings.managerShowEmployees;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                EmployeeAvatar(name: currentUser.fullName, hexColor: currentUser.avatarColor, radius: 26),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(currentUser.fullName, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                      Text('${currentUser.jobTitle} • ${currentUser.departmentName ?? ""}', style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                      const SizedBox(height: 4),
                      Text(
                        'الوردية: ${currentUser.shiftName ?? "صباحية"} (${currentUser.shiftStartTime ?? "08:30"} – ${currentUser.shiftEndTime ?? "16:30"})',
                        style: const TextStyle(fontSize: 12, color: AppColors.primaryDark, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                StatusBadge(
                  label: MasarLabels.role(currentUser.role),
                  color: MasarLabels.roleColor(currentUser.role),
                  backgroundColor: MasarLabels.roleBg(currentUser.role),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _MenuCard(
          icon: Icons.manage_accounts_rounded,
          color: AppColors.primaryDark,
          title: currentUser.isOwner
              ? 'تغيير بيانات الدخول وإدارة المالك'
              : 'تغيير البريد الإلكتروني وكلمة المرور',
          subtitle: currentUser.isOwner
              ? 'تحديث بريدك وكلمتك، وتفريغ/تهيئة البيانات والنسخ الاحتياطي'
              : 'تحديث البريد الإلكتروني وكلمة المرور الخاصة بحسابك',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => OwnerControlScreen(api: api, currentUser: currentUser),
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (canManageZone) ...[
          _MenuCard(
            icon: Icons.edit_location_alt_rounded,
            color: AppColors.primary,
            title: 'إعدادات الحضور والانصراف والنطاق الجغرافي',
            subtitle: 'تحديد النطاق الجغرافي للشركة على GPS وأقصى وقت للحضور والانصراف',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => AttendanceRulesScreen(api: api)),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (canApproveRegs) ...[
          _MenuCard(
            icon: Icons.person_add_alt_1_outlined,
            color: AppColors.warning,
            title: 'طلبات تسجيل الحسابات الجديدة',
            subtitle: 'مراجعة طلبات المستخدمين والعملاء وتحديد الصلاحيات',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => RegistrationRequestsScreen(api: api)),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (isAdmin) ...[
          _MenuCard(
            icon: Icons.vpn_key_rounded,
            color: AppColors.primary,
            title: 'حالة الاشتراك وتفعيل الرخصة',
            subtitle: 'معرّف الخادم، الأيام المتبقية، وتجديد الرخصة',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => LicenseScreen(api: api)),
            ),
          ),
          const SizedBox(height: 10),
          _MenuCard(
            icon: Icons.lock_reset_rounded,
            color: AppColors.danger,
            title: 'طلبات استعادة كلمة المرور',
            subtitle: 'اعتماد طلبات الموظفين والعملاء وتعيين كلمة مرور مؤقتة',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => PasswordResetRequestsScreen(api: api)),
            ),
          ),
          const SizedBox(height: 10),
          _MenuCard(
            icon: Icons.cloud_upload_outlined,
            color: AppColors.secondary,
            title: 'إدارة الصور والنسخ الاحتياطي',
            subtitle: 'مدة حفظ الصور، التنبيهات، والأرشفة حسب اليوم والفرع',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => StorageBackupScreen(api: api)),
            ),
          ),
          const SizedBox(height: 10),
          _MenuCard(
            icon: Icons.tune_rounded,
            color: AppColors.primaryDark,
            title: 'إعدادات واجهة البرنامج',
            subtitle: 'التحكم فيما يظهر في الرئيسية وشاشات المديرين والفنيين',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => UiSettingsScreen(
                  api: api,
                  currentSettings: uiSettings,
                  onSaved: onUiSettingsChanged,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (canDepts) ...[
          _MenuCard(
            icon: Icons.apartment_rounded,
            color: AppColors.primary,
            title: 'الأقسام ومديروها',
            subtitle: 'عرض الأقسام، تعيين مدير لكل قسم، وإضافة أقسام جديدة',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => DepartmentsScreen(api: api, currentUser: currentUser, initialTab: 0)),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (canRequests) ...[
          _MenuCard(
            icon: Icons.swap_horiz_rounded,
            color: AppColors.secondary,
            title: 'الطلبات الداخلية بين الأقسام',
            subtitle: 'طلب قطع غيار أو معدات وتحويل الطلب من قسم لقسم',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => DepartmentsScreen(api: api, currentUser: currentUser, initialTab: 1)),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (canPerms) ...[
          _MenuCard(
            icon: Icons.admin_panel_settings_outlined,
            color: AppColors.purple,
            title: 'إدارة صلاحيات الموظفين',
            subtitle: 'تحديد وتعديل صلاحيات كل موظف بمفاتيح سهلة',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => PermissionsScreen(api: api, currentUser: currentUser)),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (canEvals) ...[
          _MenuCard(
            icon: Icons.analytics_outlined,
            color: AppColors.warning,
            title: 'تقييم أداء الفنيين وأسباب الرفض',
            subtitle: 'متابعة المهام المنجزة والمرفوضة وتقارير الفنيين',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => EvaluationsScreen(api: api)),
            ),
          ),
          const SizedBox(height: 10),
        ],
        _MenuCard(
          icon: Icons.inventory_2_outlined,
          color: AppColors.primaryDark,
          title: 'المخزون وقطع الغيار',
          subtitle: 'متابعة الأرصدة، تنبيهات النقص، وصرف وتوريد القطع',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => InventoryScreen(api: api, currentUser: currentUser)),
          ),
        ),
        const SizedBox(height: 10),
        if (canEmps) ...[
          _MenuCard(
            icon: Icons.groups_outlined,
            color: AppColors.success,
            title: 'دليل الموظفين',
            subtitle: 'البحث، تفاصيل الموظف، التقييم، سجل الحضور والصلاحيات',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('دليل الموظفين')),
                  body: EmployeesScreen(api: api, currentUser: currentUser),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        _MenuCard(
          icon: Icons.auto_awesome_rounded,
          color: AppColors.primary,
          title: 'المساعد الذكي والدليل المصوّر',
          subtitle: 'ابحث واسأل AI عن أي شاشة أو ميزة مع شرح بالأرقام',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => HelpAssistantScreen(
                api: api,
                currentUser: currentUser,
                currentScreenKey: 'license',
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (isMgr || currentUser.can('monitor_all_orders')) ...[
          _MenuCard(
            icon: Icons.fact_check_outlined,
            color: AppColors.danger,
            title: 'مراقب الطلبات والجودة',
            subtitle: 'مراجعة كل طلبات العملاء والمهام وإرسال تنبيهات للمديرين',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => MonitorScreen(api: api, currentUser: currentUser)),
            ),
          ),
          const SizedBox(height: 10),
        ],
        _MenuCard(
          icon: Icons.label_outline_rounded,
          color: AppColors.secondary,
          title: 'تصميم ملصق وإيصال حراري',
          subtitle: 'طباعة ملصق التعريف مخصص أو إيصال عملاء (5.7–7.9 سم)',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const StickerAndReceiptScreen()),
          ),
        ),
        const SizedBox(height: 10),
        _MenuCard(
          icon: Icons.palette_outlined,
          color: AppColors.purple,
          title: 'قوالب تصميم الشاشات',
          subtitle: 'اختيار قالب التصميم أو تحديد القوالب المسموحة للإدارة',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => ThemePresetsScreen(api: api, currentUser: currentUser)),
          ),
        ),
        const SizedBox(height: 10),
        _MenuCard(
          icon: Icons.notifications_outlined,
          color: AppColors.info,
          title: 'مركز الإشعارات والتذكيرات',
          subtitle: 'تنبيهات مهامك، الرفض، والطلبات الداخلية',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => NotificationsScreen(api: api, onUnreadChanged: onUnreadChanged)),
          ),
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: onLogout,
          icon: const Icon(Icons.logout_rounded, color: AppColors.danger),
          label: const Text('تسجيل الخروج', style: TextStyle(color: AppColors.danger)),
        ),
      ],
    );
  }
}

class _MenuCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _MenuCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.14),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
        trailing: const Icon(Icons.chevron_left_rounded),
      ),
    );
  }
}
