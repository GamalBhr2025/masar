import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';

class ThemePresetsScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;

  const ThemePresetsScreen({
    super.key,
    required this.api,
    required this.currentUser,
  });

  @override
  State<ThemePresetsScreen> createState() => _ThemePresetsScreenState();
}

class _ThemePresetsScreenState extends State<ThemePresetsScreen> {
  static const _presets = [
    ('teal', 'مسار الأخضر الرسمي', Color(0xFF0F766E), Color(0xFFF8FAFC)),
    ('blue', 'الأزرق المؤسسي', Color(0xFF1D4ED8), Color(0xFFF1F5F9)),
    ('dark', 'الوضع الداكن المريح', Color(0xFF14B8A6), Color(0xFF0F172A)),
    ('amber', 'العنبري الكلاسيكي', Color(0xFFB45309), Color(0xFFFFFBEB)),
  ];

  bool _loading = true;
  String _defaultTheme = 'teal';
  List<String> _allowed = ['teal', 'blue', 'dark', 'amber'];
  bool _allowUserSwitch = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await widget.api.getThemeConfig();
      final cfg = (res['config'] as Map?) ?? {};
      if (!mounted) return;
      setState(() {
        _defaultTheme = (cfg['default_theme'] as String?) ?? 'teal';
        _allowed = (cfg['allowed_themes'] as List<dynamic>? ?? ['teal', 'blue', 'dark', 'amber'])
            .map((e) => e.toString())
            .toList();
        _allowUserSwitch = cfg['allow_user_switch'] != false;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_allowed.isEmpty) return;
    if (!_allowed.contains(_defaultTheme)) _defaultTheme = _allowed.first;
    try {
      ThemeController.setTheme(_defaultTheme);
      final res = await widget.api.saveThemeConfig(
        defaultTheme: _defaultTheme,
        allowedThemes: _allowed,
        allowUserSwitch: _allowUserSwitch,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text((res['message'] as String?) ?? 'تم حفظ وتطبيق قالب التصميم فوراً'),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: AppColors.danger),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.currentUser.role == 'admin';
    return Scaffold(
      appBar: AppBar(title: const Text('قوالب تصميم الشاشات')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
                if (isAdmin)
                  Card(
                    child: SwitchListTile(
                      value: _allowUserSwitch,
                      onChanged: (v) => setState(() => _allowUserSwitch = v),
                      title: const Text('السماح للموظفين باختيار القالب', style: TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: const Text('يمكنك تقييد الخيارات المسموح بها أدناه'),
                    ),
                  ),
                const SizedBox(height: 10),
                ..._presets.map((p) {
                  final id = p.$1;
                  final isSelected = _defaultTheme == id;
                  final isAllowed = _allowed.contains(id);
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: p.$3,
                        child: isSelected ? const Icon(Icons.check_rounded, color: Colors.white) : null,
                      ),
                      title: Text(p.$2, style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text(isAllowed ? 'اضغط للتجربة والتطبيق الفوري' : 'مقفل من الإدارة'),
                      trailing: isAdmin
                          ? Checkbox(
                              value: isAllowed,
                              onChanged: (v) {
                                setState(() {
                                  if (v == true && !_allowed.contains(id)) {
                                    _allowed.add(id);
                                  } else if (v == false && _allowed.length > 1) {
                                    _allowed.remove(id);
                                  }
                                });
                              },
                            )
                          : (isSelected ? const Icon(Icons.check_circle_rounded, color: AppColors.primary) : null),
                      onTap: isAllowed
                          ? () {
                              setState(() => _defaultTheme = id);
                              ThemeController.setTheme(id);
                            }
                          : null,
                    ),
                  );
                }),
                const SizedBox(height: 12),
                if (isAdmin)
                  FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('حفظ حدود القوالب والقالب الافتراضي'),
                  )
                else
                  FilledButton.icon(
                    onPressed: () {
                      ThemeController.setTheme(_defaultTheme);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم تطبيق القالب فوراً على التطبيق'), backgroundColor: AppColors.success),
                      );
                    },
                    icon: const Icon(Icons.palette_outlined),
                    label: const Text('اعتماد القالب المحدد'),
                  ),
              ],
            ),
    );
  }
}
