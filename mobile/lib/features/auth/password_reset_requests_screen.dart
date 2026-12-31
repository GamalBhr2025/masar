import 'package:material_ui/material_ui.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';

class PasswordResetRequestsScreen extends StatefulWidget {
  final MasarApiClient api;

  const PasswordResetRequestsScreen({super.key, required this.api});

  @override
  State<PasswordResetRequestsScreen> createState() => _PasswordResetRequestsScreenState();
}

class _PasswordResetRequestsScreenState extends State<PasswordResetRequestsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _requests = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.api.getPasswordResetRequests();
      if (!mounted) return;
      setState(() => _requests = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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

  Future<void> _approve(Map<String, dynamic> req) async {
    final passCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تعيين كلمة مرور لـ ${req['full_name'] ?? req['email']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: passCtrl,
              decoration: const InputDecoration(
                labelText: 'كلمة المرور المؤقتة (6 أحرف+)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: 'ملاحظة (اختياري)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('اعتماد')),
        ],
      ),
    );
    if (ok != true) return;
    if (passCtrl.text.length < 6) {
      _toast('كلمة المرور يجب أن تكون 6 أحرف على الأقل', isError: true);
      return;
    }
    try {
      final res = await widget.api.resolvePasswordResetRequest(
        id: req['id'] as int,
        action: 'approve',
        newPassword: passCtrl.text,
        reviewNote: noteCtrl.text.trim(),
      );
      _toast((res['message'] ?? 'تمت الموافقة') as String);
      await _load();
    } catch (e) {
      _toast(e.toString(), isError: true);
    }
  }

  Future<void> _reject(Map<String, dynamic> req) async {
    try {
      final res = await widget.api.resolvePasswordResetRequest(
        id: req['id'] as int,
        action: 'reject',
      );
      _toast((res['message'] ?? 'تم رفض الطلب') as String);
      await _load();
    } catch (e) {
      _toast(e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('طلبات استعادة كلمة المرور'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!, style: const TextStyle(color: AppColors.danger)))
              : _requests.isEmpty
                  ? const Center(child: Text('لا توجد طلبات استعادة كلمة مرور حالياً.'))
                  : ListView.builder(
                      padding: const EdgeInsets.all(14),
                      itemCount: _requests.length,
                      itemBuilder: (ctx, i) {
                        final r = _requests[i];
                        final isPending = r['status'] == 'pending';
                        final statusLabel = isPending
                            ? 'قيد الانتظار'
                            : r['status'] == 'approved'
                                ? 'تمت الموافقة'
                                : 'مرفوض';
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${r['full_name'] ?? ''} (${r['email'] ?? ''})',
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                                      ),
                                    ),
                                    Text(
                                      statusLabel,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: isPending
                                            ? AppColors.warning
                                            : r['status'] == 'approved'
                                                ? AppColors.success
                                                : AppColors.danger,
                                      ),
                                    ),
                                  ],
                                ),
                                if ((r['note'] ?? '').toString().isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text('ملاحظة: ${r['note']}', style: const TextStyle(fontSize: 12.5)),
                                ],
                                const SizedBox(height: 4),
                                Text(
                                  'التاريخ: ${r['created_at'] ?? ''}',
                                  style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                                ),
                                if (isPending) ...[
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton.icon(
                                          onPressed: () => _approve(r),
                                          icon: const Icon(Icons.check_rounded, size: 18),
                                          label: const Text('تعيين كلمة مرور'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      OutlinedButton.icon(
                                        onPressed: () => _reject(r),
                                        icon: const Icon(Icons.close_rounded, size: 18),
                                        label: const Text('رفض'),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
    );
  }
}
