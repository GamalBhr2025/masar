import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class LicenseScreen extends StatefulWidget {
  final MasarApiClient api;

  const LicenseScreen({super.key, required this.api});

  @override
  State<LicenseScreen> createState() => _LicenseScreenState();
}

class _LicenseScreenState extends State<LicenseScreen> {
  bool _loading = true;
  bool _activating = false;
  String? _error;
  Map<String, dynamic> _license = {};
  final _keyCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    super.dispose();
  }

  String _planLabel(String plan) {
    switch (plan) {
      case 'grace':
        return 'تفعيل مؤقت (فترة سماح)';
      case 'trial':
        return 'تجريبي';
      case 'monthly':
        return 'شهري';
      case 'yearly':
        return 'سنوي';
      case 'lifetime':
        return 'مفتوح (دائم)';
      default:
        return 'غير مفعّل';
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.api.getLicenseStatus();
      if (!mounted) return;
      setState(() => _license = res);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _activate() async {
    final key = _keyCtrl.text.trim();
    if (key.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الصق كود التفعيل الصادر من تطبيق «مفتاح المالك»')),
      );
      return;
    }
    setState(() => _activating = true);
    try {
      final res = await widget.api.activateLicense(key);
      if (!mounted) return;
      _keyCtrl.clear();
      setState(() => _license = Map<String, dynamic>.from((res['license'] as Map?) ?? {}));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text((res['message'] as String?) ?? 'تم تفعيل الرخصة بنجاح')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.danger, content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _activating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final serverId = (_license['server_id'] as String?) ?? '—';
    final readOnly = _license['read_only'] == true;
    final valid = _license['valid'] == true;
    final plan = (_license['plan'] as String?) ?? 'none';
    final expiresAt = (_license['expires_at'] as String?) ?? '';
    final daysRemaining = _license['days_remaining'];
    final maxUsers = (_license['max_users'] as int?) ?? 0;
    final activeUsers = (_license['active_users'] as int?) ?? 0;
    final company = (_license['company_name'] as String?) ?? '';

    return Scaffold(
      appBar: AppBar(title: const Text('حالة الاشتراك وتفعيل الرخصة')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ErrorBanner(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      if (readOnly)
                        Card(
                          color: AppColors.warningSoft,
                          child: ListTile(
                            leading: const Icon(Icons.lock_clock_rounded, color: AppColors.warning),
                            title: const Text('النظام في وضع القراءة فقط', style: TextStyle(fontWeight: FontWeight.w800)),
                            subtitle: Text((_license['reason'] as String?) ?? 'يرجى تجديد الرخصة للاستمرار.'),
                          ),
                        ),
                      if (readOnly) const SizedBox(height: 10),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('بيانات الاشتراك الحالية', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                                  StatusBadge(
                                    label: valid && !readOnly ? 'ساري' : 'قراءة فقط',
                                    color: valid && !readOnly ? AppColors.success : AppColors.warning,
                                    backgroundColor: valid && !readOnly ? AppColors.successSoft : AppColors.warningSoft,
                                  ),
                                ],
                              ),
                              const Divider(height: 20),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text('معرّف السيرفر: $serverId', style: const TextStyle(fontWeight: FontWeight.w700)),
                                  ),
                                  IconButton(
                                    tooltip: 'نسخ Server ID',
                                    onPressed: () {
                                      Clipboard.setData(ClipboardData(text: serverId));
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('تم نسخ معرّف السيرفر')),
                                      );
                                    },
                                    icon: const Icon(Icons.copy_rounded, size: 19),
                                  ),
                                ],
                              ),
                              if (company.isNotEmpty) Text('الشركة: $company'),
                              const SizedBox(height: 4),
                              Text('نوع الاشتراك: ${_planLabel(plan)}'),
                              const SizedBox(height: 4),
                              Text(
                                expiresAt.isEmpty
                                    ? 'تاريخ الانتهاء: مفتوح (بدون انتهاء)'
                                    : 'تاريخ الانتهاء: ${expiresAt.length >= 10 ? expiresAt.substring(0, 10) : expiresAt}${daysRemaining != null ? " (متبقي $daysRemaining يوم)" : ""}',
                              ),
                              const SizedBox(height: 4),
                              Text(
                                maxUsers > 0
                                    ? 'المستخدمون النشطون: $activeUsers / $maxUsers'
                                    : 'المستخدمون النشطون: $activeUsers (غير محدود)',
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text('تفعيل أو تجديد الرخصة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                              const SizedBox(height: 6),
                              const Text(
                                'الصق كود التفعيل الموقّع (MASAR-...) الصادر من تطبيق «مفتاح المالك».',
                                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _keyCtrl,
                                maxLines: 4,
                                textDirection: TextDirection.ltr,
                                decoration: const InputDecoration(
                                  labelText: 'كود التفعيل (MASAR-...)',
                                  hintText: 'MASAR-...',
                                ),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: _activating ? null : _activate,
                                icon: const Icon(Icons.vpn_key_rounded),
                                label: Text(_activating ? 'جاري التفعيل...' : 'تفعيل / تجديد الآن'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}
