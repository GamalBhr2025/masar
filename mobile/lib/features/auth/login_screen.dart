import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';

class LoginScreen extends StatefulWidget {
  final MasarApiClient api;
  final ValueChanged<Employee> onLoggedIn;

  const LoginScreen({
    super.key,
    required this.api,
    required this.onLoggedIn,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController(text: 'admin@masar.local');
  final _passCtrl = TextEditingController(text: 'Masar@2026');
  late final TextEditingController _serverCtrl = TextEditingController(text: widget.api.baseUrl);
  bool _loading = false;
  bool _obscure = true;
  bool _showServer = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _serverCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    widget.api.setBaseUrl(_serverCtrl.text);
    try {
      final (_, user) = await widget.api.login(_emailCtrl.text.trim(), _passCtrl.text);
      if (!mounted) return;
      widget.onLoggedIn(user);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _fillDemo(String email) {
    setState(() {
      _emailCtrl.text = email;
      _passCtrl.text = 'Masar@2026';
      _error = null;
    });
  }

  Future<void> _openRegisterRequestSheet() async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final jobCtrl = TextEditingController();
    final companyCtrl = TextEditingController();
    final branchCountCtrl = TextEditingController(text: '1');
    final noteCtrl = TextEditingController();
    String accountType = 'employee';
    widget.api.setBaseUrl(_serverCtrl.text);
    final depts = await widget.api.getPublicDepartments();
    int? deptId = depts.isNotEmpty ? depts.first['id'] as int? : null;
    bool submitting = false;

    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('طلب تسجيل حساب جديد', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                const Text(
                  'لن يتم تفعيل الدخول إلا بعد موافقة مدير النظام وتحديد الصلاحيات.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('موظف بالشركة'),
                      selected: accountType == 'employee',
                      onSelected: (_) => setS(() => accountType = 'employee'),
                    ),
                    ChoiceChip(
                      label: const Text('عميل (صيانة فروع)'),
                      selected: accountType == 'client',
                      onSelected: (_) => setS(() => accountType = 'client'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'الاسم الكامل *')),
                if (accountType == 'client') ...[
                  const SizedBox(height: 8),
                  TextField(controller: companyCtrl, decoration: const InputDecoration(labelText: 'اسم المكان / الشركة *')),
                  const SizedBox(height: 8),
                  TextField(
                    controller: branchCountCtrl,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'عدد الفروع'),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: emailCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'البريد الإلكتروني *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phoneCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'رقم الهاتف'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'كلمة المرور المطلوبة (6 أحرف على الأقل) *'),
                ),
                const SizedBox(height: 8),
                if (accountType == 'employee') ...[
                  TextField(controller: jobCtrl, decoration: const InputDecoration(labelText: 'المسمى الوظيفي المطلوب')),
                  const SizedBox(height: 8),
                  if (depts.isNotEmpty)
                    DropdownButtonFormField<int?>(
                      initialValue: deptId,
                      decoration: const InputDecoration(labelText: 'القسم المقترح'),
                      items: depts
                          .map((d) => DropdownMenuItem<int?>(value: d['id'] as int, child: Text('${d['name']}')))
                          .toList(),
                      onChanged: (v) => setS(() => deptId = v),
                    ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: accountType == 'client'
                        ? 'أسماء الفروع والمسؤولين (اختياري)'
                        : 'ملاحظة للإدارة (اختياري)',
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: submitting
                      ? null
                      : () async {
                          if (nameCtrl.text.trim().isEmpty || !emailCtrl.text.contains('@') || passCtrl.text.length < 6) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(content: Text('أكمل الاسم والبريد وكلمة المرور (6 أحرف على الأقل)')),
                            );
                            return;
                          }
                          setS(() => submitting = true);
                          try {
                            final msg = await widget.api.submitRegistrationRequest({
                              'account_type': accountType,
                              'company_name': companyCtrl.text.trim(),
                              'branch_count': int.tryParse(branchCountCtrl.text) ?? 1,
                              'full_name': nameCtrl.text.trim(),
                              'email': emailCtrl.text.trim(),
                              'phone': phoneCtrl.text.trim(),
                              'password': passCtrl.text,
                              'job_title': jobCtrl.text.trim(),
                              'requested_department_id': deptId,
                              'note': noteCtrl.text.trim(),
                            });
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                            }
                          } on ApiException catch (e) {
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(backgroundColor: AppColors.danger, content: Text(e.message)),
                              );
                            }
                          } finally {
                            if (ctx.mounted) setS(() => submitting = false);
                          }
                        },
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: const Text('إرسال طلب التسجيل للمراجعة'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [AppColors.primary, AppColors.secondary],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: Colors.white24,
                                child: Icon(Icons.support_agent_rounded, color: Colors.white, size: 28),
                              ),
                              SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'مسار',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 28,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      'إدارة الموظفين وفريق الدعم الفني',
                                      style: TextStyle(color: Colors.white70, fontSize: 13),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'تسجيل الدخول',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'أدخل بيانات حسابك للوصول إلى لوحة التحكم والتذاكر',
                              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                            ),
                            const SizedBox(height: 18),
                            TextFormField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              textDirection: TextDirection.ltr,
                              decoration: const InputDecoration(
                                labelText: 'البريد الإلكتروني',
                                prefixIcon: Icon(Icons.email_outlined),
                              ),
                              validator: (v) =>
                                  (v == null || !v.contains('@')) ? 'أدخل بريداً إلكترونياً صالحاً' : null,
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _passCtrl,
                              obscureText: _obscure,
                              textDirection: TextDirection.ltr,
                              decoration: InputDecoration(
                                labelText: 'كلمة المرور',
                                prefixIcon: const Icon(Icons.lock_outline_rounded),
                                suffixIcon: IconButton(
                                  onPressed: () => setState(() => _obscure = !_obscure),
                                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                                ),
                              ),
                              validator: (v) =>
                                  (v == null || v.length < 6) ? 'كلمة المرور قصيرة جداً' : null,
                            ),
                            const SizedBox(height: 10),
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: TextButton.icon(
                                onPressed: () => setState(() => _showServer = !_showServer),
                                icon: const Icon(Icons.dns_outlined, size: 18),
                                label: Text(_showServer ? 'إخفاء إعدادات الخادم' : 'عنوان الخادم (API)'),
                              ),
                            ),
                            if (_showServer) ...[
                              TextFormField(
                                controller: _serverCtrl,
                                textDirection: TextDirection.ltr,
                                decoration: const InputDecoration(
                                  labelText: 'رابط خادم Node.js',
                                  hintText: 'http://10.0.2.2:4000',
                                  prefixIcon: Icon(Icons.link_rounded),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            if (_error != null) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.dangerSoft,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  _error!,
                                  style: const TextStyle(color: AppColors.danger, fontSize: 13),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            FilledButton(
                              onPressed: _loading ? null : _submit,
                              child: _loading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Text('دخول إلى مسار'),
                            ),
                            const SizedBox(height: 10),
                            if (const bool.fromEnvironment('ALLOW_DEMO', defaultValue: true))
                              OutlinedButton.icon(
                                onPressed: _loading
                                    ? null
                                    : () {
                                        final user = widget.api.startDemoMode(_emailCtrl.text.trim());
                                        widget.onLoggedIn(user);
                                      },
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: const Text('تجربة سريعة بدون خادم (بيانات تجريبية)'),
                              ),
                            const SizedBox(height: 6),
                            TextButton.icon(
                              onPressed: _loading ? null : _openRegisterRequestSheet,
                              icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                              label: const Text('مستخدم جديد؟ طلب تسجيل حساب (بموافقة الإدارة)'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (const bool.fromEnvironment('ALLOW_DEMO', defaultValue: true)) ...[
                      const SizedBox(height: 18),
                      const Text(
                        'حسابات تجريبية سريعة (كلمة المرور: Masar@2026)',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ActionChip(
                            avatar: const Icon(Icons.admin_panel_settings_outlined, size: 18),
                            label: const Text('مدير النظام'),
                            onPressed: () => _fillDemo('admin@masar.local'),
                          ),
                          ActionChip(
                            avatar: const Icon(Icons.supervisor_account_outlined, size: 18),
                            label: const Text('مشرف الدعم'),
                            onPressed: () => _fillDemo('supervisor@masar.local'),
                          ),
                          ActionChip(
                            avatar: const Icon(Icons.engineering_outlined, size: 18),
                            label: const Text('فني دعم'),
                            onPressed: () => _fillDemo('agent@masar.local'),
                          ),
                          ActionChip(
                            avatar: const Icon(Icons.account_balance_wallet_outlined, size: 18),
                            label: const Text('محاسب'),
                            onPressed: () => _fillDemo('accountant@masar.local'),
                          ),
                          ActionChip(
                            avatar: const Icon(Icons.storefront_outlined, size: 18),
                            label: const Text('عميل'),
                            onPressed: () => _fillDemo('client@masar.local'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
