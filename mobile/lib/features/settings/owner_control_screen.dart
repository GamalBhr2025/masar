import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';

class OwnerControlScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final bool openCredentialsOnly;

  const OwnerControlScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.openCredentialsOnly = false,
  });

  @override
  State<OwnerControlScreen> createState() => _OwnerControlScreenState();
}

class _OwnerControlScreenState extends State<OwnerControlScreen> {
  final _curPassCtrl = TextEditingController();
  late final TextEditingController _newEmailCtrl = TextEditingController(text: widget.currentUser.email);
  final _newPassCtrl = TextEditingController();

  final _ownerCodeCtrl = TextEditingController();
  final _initEmailCtrl = TextEditingController();
  final _initPassCtrl = TextEditingController();
  final _initNameCtrl = TextEditingController();

  bool _loadingCred = false;
  bool _loadingOwner = false;
  bool _busyAction = false;
  String? _ownerError;
  String _serverId = '';
  Map<String, dynamic> _counts = {};
  List<Map<String, dynamic>> _backups = [];

  bool get _showOwnerPanel => widget.currentUser.isOwner && !widget.openCredentialsOnly;

  @override
  void initState() {
    super.initState();
    if (_showOwnerPanel) _loadOwnerStatus();
  }

  @override
  void dispose() {
    _curPassCtrl.dispose();
    _newEmailCtrl.dispose();
    _newPassCtrl.dispose();
    _ownerCodeCtrl.dispose();
    _initEmailCtrl.dispose();
    _initPassCtrl.dispose();
    _initNameCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppColors.danger : AppColors.success,
      ),
    );
  }

  Future<void> _loadOwnerStatus() async {
    setState(() {
      _loadingOwner = true;
      _ownerError = null;
    });
    try {
      final res = await widget.api.getOwnerStatus();
      if (!mounted) return;
      setState(() {
        _serverId = (res['server_id'] ?? '') as String;
        _counts = Map<String, dynamic>.from((res['counts'] as Map?) ?? {});
        _backups = ((res['backups'] as List?) ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      });
    } catch (e) {
      if (mounted) setState(() => _ownerError = e.toString());
    } finally {
      if (mounted) setState(() => _loadingOwner = false);
    }
  }

  Future<void> _saveCredentials() async {
    final cur = _curPassCtrl.text;
    final email = _newEmailCtrl.text.trim();
    final pass = _newPassCtrl.text;
    if (cur.isEmpty) {
      _toast('أدخل كلمة المرور الحالية أولاً', isError: true);
      return;
    }
    setState(() => _loadingCred = true);
    try {
      final res = await widget.api.updateMyCredentials(
        currentPassword: cur,
        email: email.isNotEmpty ? email : null,
        newPassword: pass.isNotEmpty ? pass : null,
      );
      _curPassCtrl.clear();
      _newPassCtrl.clear();
      _toast((res['message'] ?? 'تم تحديث بيانات الدخول بنجاح') as String);
    } catch (e) {
      _toast(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loadingCred = false);
    }
  }

  Future<void> _createBackup() async {
    setState(() => _busyAction = true);
    try {
      final res = await widget.api.createOwnerBackup();
      _toast((res['message'] ?? 'تم إنشاء النسخة الاحتياطية') as String);
      await _loadOwnerStatus();
    } catch (e) {
      _toast(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<bool> _confirmDialog(String title, String body, String confirmLabel, {bool danger = false}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: AppColors.danger) : null,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _wipeData() async {
    final code = _ownerCodeCtrl.text.trim();
    if (code.isEmpty) {
      _toast('ألصق كود موافقة المالك (wipe) أولاً', isError: true);
      return;
    }
    final ok = await _confirmDialog(
      'تأكيد تفريغ البيانات',
      'سيتم أخذ نسخة احتياطية إلزامية تلقائياً ثم تفريغ جميع البيانات وإبقاء حساب المالك فقط. هل تريد المتابعة؟',
      'نعم، فرّغ البيانات',
      danger: true,
    );
    if (!ok) return;
    setState(() => _busyAction = true);
    try {
      final res = await widget.api.wipeDatabase(ownerCode: code);
      _ownerCodeCtrl.clear();
      _toast((res['message'] ?? 'تم تفريغ البيانات') as String);
      await _loadOwnerStatus();
    } catch (e) {
      _toast(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _initData(String mode) async {
    final code = _ownerCodeCtrl.text.trim();
    if (code.isEmpty) {
      _toast('ألصق كود موافقة المالك (${mode == "demo" ? "seed_demo" : "init_clean"}) أولاً', isError: true);
      return;
    }
    final title = mode == 'demo' ? 'توليد بيانات تجريبية' : 'تهيئة شركة جديدة فارغة';
    final msg = mode == 'demo'
        ? 'سيتم أخذ نسخة احتياطية ثم استبدال البيانات ببيانات تجريبية للاختبار.'
        : 'سيتم أخذ نسخة احتياطية ثم تصفير البيانات وتهيئة حساب المالك بالبيانات الجديدة.';
    final ok = await _confirmDialog(title, msg, 'تأكيد التنفيذ', danger: true);
    if (!ok) return;
    setState(() => _busyAction = true);
    try {
      final res = await widget.api.initOwnerData(
        mode: mode,
        ownerCode: code,
        adminName: _initNameCtrl.text.trim(),
        adminEmail: _initEmailCtrl.text.trim(),
        adminPassword: _initPassCtrl.text,
      );
      _ownerCodeCtrl.clear();
      _initPassCtrl.clear();
      _toast((res['message'] ?? 'تم التنفيذ بنجاح') as String);
      await _loadOwnerStatus();
    } catch (e) {
      _toast(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _restoreBackup(String filename) async {
    final code = _ownerCodeCtrl.text.trim();
    if (code.isEmpty) {
      _toast('ألصق كود موافقة المالك (restore_backup) في الأعلى أولاً', isError: true);
      return;
    }
    final ok = await _confirmDialog(
      'استعادة نسخة احتياطية',
      'هل تريد استعادة الملف ($filename)؟ سيتم حفظ نسخة من الحالة الحالية قبل الاستعادة.',
      'استعادة الآن',
      danger: true,
    );
    if (!ok) return;
    setState(() => _busyAction = true);
    try {
      final res = await widget.api.restoreOwnerBackup(filename: filename, ownerCode: code);
      _ownerCodeCtrl.clear();
      _toast((res['message'] ?? 'تمت الاستعادة بنجاح') as String);
      await _loadOwnerStatus();
    } catch (e) {
      _toast(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_showOwnerPanel ? 'لوحة المالك وبيانات الدخول' : 'تغيير بيانات الدخول'),
        actions: [
          if (_showOwnerPanel)
            IconButton(onPressed: _loadOwnerStatus, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // Section 1: Change own email & password
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.manage_accounts_rounded, color: AppColors.primary),
                      SizedBox(width: 8),
                      Text(
                        'تغيير البريد الإلكتروني وكلمة المرور',
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _curPassCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'كلمة المرور الحالية (مطلوبة للتأكيد)',
                      prefixIcon: Icon(Icons.lock_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _newEmailCtrl,
                    textDirection: TextDirection.ltr,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'البريد الإلكتروني الجديد',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _newPassCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'كلمة المرور الجديدة (اختياري)',
                      prefixIcon: Icon(Icons.password_rounded),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _loadingCred ? null : _saveCredentials,
                    icon: const Icon(Icons.save_rounded),
                    label: Text(_loadingCred ? 'جاري الحفظ...' : 'حفظ بيانات الدخول'),
                  ),
                ],
              ),
            ),
          ),

          if (_showOwnerPanel) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.admin_panel_settings_rounded, color: AppColors.danger),
                        SizedBox(width: 8),
                        Text(
                          'إدارة المالك الحصرية للبيانات',
                          style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'هذا القسم لا يظهر إلا لك (المالك). أي تفريغ أو تهيئة أو استعادة تتطلب كود موافقة لمرة واحدة من تطبيق «مفتاح المالك».',
                      style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    if (_loadingOwner)
                      const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
                    else if (_ownerError != null)
                      Text(_ownerError!, style: const TextStyle(color: AppColors.danger))
                    else ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'معرّف السيرفر: $_serverId',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                              ),
                            ),
                            IconButton(
                              tooltip: 'نسخ معرّف السيرفر',
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: _serverId));
                                _toast('تم نسخ معرّف السيرفر: $_serverId');
                              },
                              icon: const Icon(Icons.copy_rounded, size: 18),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _StatChip(label: 'الموظفون', value: '${_counts['employees'] ?? 0}'),
                          _StatChip(label: 'المهام', value: '${_counts['tickets'] ?? 0}'),
                          _StatChip(label: 'العملاء', value: '${_counts['clients'] ?? 0}'),
                          _StatChip(label: 'الحضور', value: '${_counts['attendance'] ?? 0}'),
                          _StatChip(label: 'الطلبات', value: '${_counts['internal_requests'] ?? 0}'),
                          _StatChip(label: 'المخزون', value: '${_counts['inventory_items'] ?? 0}'),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                    TextField(
                      controller: _ownerCodeCtrl,
                      maxLines: 2,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'كود موافقة المالك (OWNER-...)',
                        hintText: 'ولّده من تطبيق مفتاح المالك v1.3.0',
                        prefixIcon: Icon(Icons.vpn_key_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      onPressed: _busyAction ? null : _createBackup,
                      icon: const Icon(Icons.backup_rounded),
                      label: const Text('أخذ نسخة احتياطية الآن'),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
                      onPressed: _busyAction ? null : _wipeData,
                      icon: const Icon(Icons.delete_forever_rounded),
                      label: const Text('تفريغ جميع البيانات (Wipe) مع نسخة احتياطية'),
                    ),
                    const SizedBox(height: 12),
                    const Divider(),
                    const Text(
                      'تهيئة داتا شركة جديدة (اختياري):',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _initNameCtrl,
                      decoration: const InputDecoration(labelText: 'اسم المدير الجديد (اختياري)'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _initEmailCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'بريد المدير الجديد (اختياري)'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _initPassCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'كلمة مرور المدير الجديد (اختياري)'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busyAction ? null : () => _initData('clean'),
                            icon: const Icon(Icons.cleaning_services_rounded, size: 18),
                            label: const Text('شركة نظيفة'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busyAction ? null : () => _initData('demo'),
                            icon: const Icon(Icons.science_outlined, size: 18),
                            label: const Text('بيانات تجريبية'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'النسخ الاحتياطية المتوفرة (${_backups.length})',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                    ),
                    const SizedBox(height: 8),
                    if (_backups.isEmpty)
                      const Text(
                        'لا توجد نسخ احتياطية حتى الآن.',
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                      )
                    else
                      ..._backups.map((b) {
                        final fname = (b['filename'] ?? '') as String;
                        final kb = ((b['size_bytes'] ?? 0) as num) / 1024;
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.storage_rounded, color: AppColors.primary),
                          title: Text(fname, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                          subtitle: Text('${kb.toStringAsFixed(1)} KB • ${b['created_at'] ?? ''}'),
                          trailing: Wrap(
                            spacing: 4,
                            children: [
                              IconButton(
                                tooltip: 'نسخ رابط التحميل',
                                onPressed: () {
                                  final url = widget.api.getOwnerBackupDownloadUrl(fname);
                                  Clipboard.setData(ClipboardData(text: url));
                                  _toast('تم نسخ رابط تحميل النسخة الاحتياطية');
                                },
                                icon: const Icon(Icons.download_rounded, size: 20),
                              ),
                              IconButton(
                                tooltip: 'استعادة هذه النسخة',
                                onPressed: _busyAction ? null : () => _restoreBackup(fname),
                                icon: const Icon(Icons.restore_rounded, size: 20, color: AppColors.warning),
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;
  const _StatChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text('$label: $value', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}
