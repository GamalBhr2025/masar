import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../auth/password_reset_requests_screen.dart';
import '../auth/registration_requests_screen.dart';
import '../departments/internal_requests_screen.dart';
import '../employees/employees_screen.dart';
import '../inventory/inventory_screen.dart';
import '../settings/attendance_rules_screen.dart';
import '../settings/owner_control_screen.dart';
import 'help_assistant_screen.dart';

/// Hands-free Arabic (Egyptian & MSA) Smart Command Assistant.
/// Lets busy managers tap once, dictate via keyboard mic (or pick a quick chip),
/// and immediately jump to the right screen or workflow respecting permissions.
class VoiceCommandSheet extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final String currentScreenKey;
  final ValueChanged<String> onNavigateTab;

  const VoiceCommandSheet({
    super.key,
    required this.api,
    required this.currentUser,
    required this.currentScreenKey,
    required this.onNavigateTab,
  });

  static Future<void> open(
    BuildContext context, {
    required MasarApiClient api,
    required Employee currentUser,
    required String currentScreenKey,
    required ValueChanged<String> onNavigateTab,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => VoiceCommandSheet(
        api: api,
        currentUser: currentUser,
        currentScreenKey: currentScreenKey,
        onNavigateTab: onNavigateTab,
      ),
    );
  }

  @override
  State<VoiceCommandSheet> createState() => _VoiceCommandSheetState();
}

class _VoiceCommandSheetState extends State<VoiceCommandSheet> {
  final _ctrl = TextEditingController();
  String _feedback = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'[\u064B-\u0652]'), '')
      .trim();

  bool _hasAny(String text, List<String> words) => words.any((w) => text.contains(_norm(w)));

  void _toast(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppColors.danger : AppColors.success,
      ),
    );
  }

  void _execute(String raw) {
    final q = _norm(raw);
    if (q.isEmpty) {
      setState(() => _feedback = 'قل أو اكتب ما تريد (مثال: «افتح المحاسب» أو «وجّه طلب للمحاسب»).');
      return;
    }

    final u = widget.currentUser;
    final nav = Navigator.of(context);

    // 1) Route / create internal request (e.g. "أعمل طلب وأوجهه للمحاسب")
    if (_hasAny(q, ['اوجه', 'وجه', 'حول', 'طلب داخلي', 'اعمل طلب']) ||
        (_hasAny(q, ['طلب']) && _hasAny(q, ['محاسب', 'مشتريات', 'صيانه', 'مالي', 'قسم']))) {
      nav.pop();
      nav.push(MaterialPageRoute(
        builder: (_) => InternalRequestsScreen(api: widget.api, currentUser: u),
      ));
      _toast('تم توجيهك إلى شاشة الطلبات الداخلية');
      return;
    }

    // 2) Registration requests (Owner or approve_registrations)
    if (_hasAny(q, ['تسجيل حساب', 'تفعيل حساب', 'قبول مستخدم', 'طلبات تسجيل', 'طلبات التفعيل'])) {
      if (!u.isOwner && u.permissions['approve_registrations'] != true) {
        setState(() => _feedback = 'عذراً، تفعيل الحسابات الجديدة متاح للمالك فقط أو من يملك صلاحيته.');
        return;
      }
      nav.pop();
      nav.push(MaterialPageRoute(builder: (_) => RegistrationRequestsScreen(api: widget.api)));
      return;
    }

    // 3) Password reset requests
    if (_hasAny(q, ['نسيت كلمه', 'استعاده كلمه', 'طلبات الباسورد', 'باسورد'])) {
      if (u.role != 'admin' && !u.isOwner) {
        setState(() => _feedback = 'هذا القسم متاح لمدير النظام أو المالك فقط.');
        return;
      }
      nav.pop();
      nav.push(MaterialPageRoute(builder: (_) => PasswordResetRequestsScreen(api: widget.api)));
      return;
    }

    // 4) Zone & Attendance rules
    if (_hasAny(q, ['الزون', 'نطاق الشركه', 'اعدادات الحضور', 'اقصي وقت', 'زون'])) {
      if (!u.isOwner && !u.can('manage_geofence')) {
        setState(() => _feedback = 'ليس لديك صلاحية تعديل إعدادات الزون وأوقات الحضور.');
        return;
      }
      nav.pop();
      nav.push(MaterialPageRoute(builder: (_) => AttendanceRulesScreen(api: widget.api)));
      return;
    }

    // 5) Owner control panel / wipe / backup / change credentials
    if (_hasAny(q, ['لوحه المالك', 'المالك', 'تفريغ', 'نسخه احتياطي', 'تغيير البريد', 'تغيير كلمه'])) {
      nav.pop();
      nav.push(MaterialPageRoute(
        builder: (_) => OwnerControlScreen(api: widget.api, currentUser: u),
      ));
      return;
    }

    // 6) Inventory / Spare parts
    if (_hasAny(q, ['مخزون', 'قطع غيار', 'المخزن'])) {
      nav.pop();
      nav.push(MaterialPageRoute(
        builder: (_) => InventoryScreen(api: widget.api, currentUser: u),
      ));
      return;
    }

    // 7) Employees
    if (_hasAny(q, ['موظفين', 'الفنيين', 'فريق العمل', 'دليل الموظفين'])) {
      nav.pop();
      nav.push(MaterialPageRoute(
        builder: (_) => EmployeesScreen(api: widget.api, currentUser: u),
      ));
      return;
    }

    // 8) Accountant / Attendance tab
    if (_hasAny(q, ['محاسب', 'حضور', 'انصراف', 'غياب', 'الجدول'])) {
      nav.pop();
      widget.onNavigateTab('attendance');
      _toast('تم فتح شاشة الحضور والانصراف');
      return;
    }

    // 9) Map tab
    if (_hasAny(q, ['خريطه', 'تحركات', 'موقع الفني', 'فين الفني'])) {
      nav.pop();
      widget.onNavigateTab('map');
      return;
    }

    // 10) Tasks tab
    if (_hasAny(q, ['مهام', 'مهمه', 'بلاغ', 'تذكره', 'شغل'])) {
      nav.pop();
      widget.onNavigateTab('tasks');
      return;
    }

    // 11) Fallback to smart help assistant
    nav.pop();
    nav.push(MaterialPageRoute(
      builder: (_) => HelpAssistantScreen(
        api: widget.api,
        currentUser: u,
        currentScreenKey: widget.currentScreenKey,
        onNavigateScreen: widget.onNavigateTab,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final quickCommands = [
      'أوجه طلب للمحاسب',
      'افتح الحضور',
      'طلبات تسجيل الحسابات',
      'إعدادات الزون',
      'افتح المهام',
      'افتح الخريطة',
      'افتح المخزون',
      if (widget.currentUser.isOwner) 'لوحة المالك',
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.primarySoft,
                  child: Icon(Icons.mic_rounded, color: AppColors.primaryDark),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('المساعد الذكي الصوتي', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                      Text(
                        'اضغط على مايك الكيبورد واتكلم — هوجّهك أو أفتحلك الشاشة فوراً',
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              autofocus: true,
              textInputAction: TextInputAction.send,
              onSubmitted: _execute,
              decoration: InputDecoration(
                hintText: 'مثال: عاوز أوجه طلب للمحاسب...',
                prefixIcon: const Icon(Icons.assistant_rounded, color: AppColors.primary),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.send_rounded, color: AppColors.primary),
                  onPressed: () => _execute(_ctrl.text),
                ),
              ),
            ),
            if (_feedback.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(_feedback, style: const TextStyle(color: AppColors.danger, fontSize: 12.5)),
            ],
            const SizedBox(height: 12),
            const Text('أوامر سريعة:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: quickCommands
                  .map((cmd) => ActionChip(
                        avatar: const Icon(Icons.bolt_rounded, size: 16),
                        label: Text(cmd, style: const TextStyle(fontSize: 12.5)),
                        onPressed: () => _execute(cmd),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => _execute(_ctrl.text),
              icon: const Icon(Icons.auto_awesome_rounded),
              label: const Text('تنفيذ الأمر الآن'),
            ),
          ],
        ),
      ),
    );
  }
}
