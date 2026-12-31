import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';

class _SettingMeta {
  final String key;
  final String label;
  final String subtitle;

  const _SettingMeta(this.key, this.label, this.subtitle);
}

class UiSettingsScreen extends StatefulWidget {
  final MasarApiClient api;
  final UiSettings currentSettings;
  final ValueChanged<UiSettings> onSaved;

  const UiSettingsScreen({
    super.key,
    required this.api,
    required this.currentSettings,
    required this.onSaved,
  });

  @override
  State<UiSettingsScreen> createState() => _UiSettingsScreenState();
}

class _UiSettingsScreenState extends State<UiSettingsScreen> {
  late Map<String, bool> _draft = widget.currentSettings.toMap();
  bool _saving = false;

  static const _dashboardItems = [
    _SettingMeta('show_dashboard_sla_header', 'شريط مؤشرات SLA العلوي', 'نسبة الالتزام ومتوسط الاستجابة والحل في الترحيب'),
    _SettingMeta('show_dashboard_kpis', 'بطاقات الإحصاءات السريعة (KPIs)', 'التذاكر النشطة، المحلولة، الحضور، وطلبات الإجازة'),
    _SettingMeta('show_dashboard_sla_bar', 'شريط تقدم اتفاقية مستوى الخدمة (SLA)', 'نسبة الالتزام الزمني بالمهام'),
    _SettingMeta('show_dashboard_urgent_tickets', 'قسم أهم التذاكر المفتوحة', 'عرض أسرع التذاكر التي تحتاج متابعة'),
    _SettingMeta('show_dashboard_workload', 'توزيع ضغط العمل على الفريق', 'عدد المهام النشطة والمحلولة لكل فني'),
  ];

  static const _managerItems = [
    _SettingMeta('manager_show_map', 'تبويب خريطة تتبع الفنيين', 'إظهار الخريطة الحية وتنبيهات المهام القريبة للمديرين'),
    _SettingMeta('manager_show_attendance', 'تبويب الحضور الجغرافي والإجازات', 'إظهار سجل الحضور الجغرافي وإحصاءات الفريق'),
    _SettingMeta('manager_show_departments', 'شاشة الأقسام ومديريها', 'عرض الأقسام وتعيين مدير لكل قسم'),
    _SettingMeta('manager_show_requests', 'شاشة الطلبات الداخلية', 'طلبات قطع الغيار والتحويل بين الأقسام'),
    _SettingMeta('manager_show_evaluations', 'شاشة تقييم الفنيين وأسباب الرفض', 'متابعة نسب الإنجاز وسجل الرفض'),
    _SettingMeta('manager_show_employees', 'دليل الموظفين وتفاصيلهم', 'البحث وتعديل البيانات وإيقاف/تفعيل الحساب'),
  ];

  static const _techItems = [
    _SettingMeta('tech_show_tasks', 'تبويب مهامي', 'عرض المهام المسندة للفني فقط'),
    _SettingMeta('tech_show_attendance', 'تبويب حضوري بالنطاق الجغرافي', 'تسجيل الحضور والانصراف داخل نطاق الشركة'),
    _SettingMeta('tech_show_attendance_history', 'قسم أوقات حضوري وانصرافي السابقة', 'إظهار سجل أيام وساعات العمل للموظف'),
    _SettingMeta('tech_show_leaves', 'قسم الإجازات والأذونات للموظف', 'تقديم ومتابعة طلبات الإجازة'),
    _SettingMeta('tech_show_requests', 'إتاحة الطلبات الداخلية للفني', 'السماح للفني العادي بفتح طلبات قطع الغيار'),
  ];

  static const _generalItems = [
    _SettingMeta('enforce_gps', 'فرض تفعيل الموقع (GPS) دائماً', 'منع استخدام التطبيق إذا كان GPS مغلقاً لجميع المستخدمين'),
  ];

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final saved = await widget.api.saveUiSettings(_draft);
      if (!mounted) return;
      widget.onSaved(saved);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ وتطبيق إعدادات واجهة البرنامج بنجاح')),
      );
      Navigator.of(context).pop(saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.danger, content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _resetDefaults() {
    setState(() => _draft = Map<String, bool>.from(UiSettings.defaults));
  }

  Widget _buildGroup(String title, IconData icon, Color color, List<_SettingMeta> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 8),
          child: Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
        ...items.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: SwitchListTile(
                value: _draft[item.key] ?? true,
                activeThumbColor: color,
                title: Text(item.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                subtitle: Text(item.subtitle, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                onChanged: (v) => setState(() => _draft[item.key] = v),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة إعدادات واجهة البرنامج'),
        actions: [
          TextButton(
            onPressed: _resetDefaults,
            child: const Text('الافتراضي'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 100),
        children: [
          Card(
            color: AppColors.primarySoft.withValues(alpha: 0.45),
            child: const Padding(
              padding: EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(Icons.tune_rounded, color: AppColors.primaryDark),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'تحكم كامل للمدير في ما يظهر في الشاشة الرئيسية، شاشات المديرين والمشرفين، وشاشات الفنيين والموظفين. تُطبّق التغييرات فوراً عند الحفظ.',
                      style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.primaryDark, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _buildGroup('الشاشة الرئيسية (لوحة القيادة)', Icons.dashboard_outlined, AppColors.primary, _dashboardItems),
          _buildGroup('شاشات المديرين والمشرفين', Icons.admin_panel_settings_outlined, AppColors.secondary, _managerItems),
          _buildGroup('شاشات الفنيين والموظفين', Icons.engineering_outlined, AppColors.purple, _techItems),
          _buildGroup('إعدادات عامة للنظام', Icons.security_rounded, AppColors.danger, _generalItems),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _saving ? null : _save,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: _saving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.save_rounded),
        label: const Text('حفظ وتطبيق الإعدادات'),
      ),
    );
  }
}
