import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class RegistrationRequestsScreen extends StatefulWidget {
  final MasarApiClient api;

  const RegistrationRequestsScreen({super.key, required this.api});

  @override
  State<RegistrationRequestsScreen> createState() => _RegistrationRequestsScreenState();
}

class _RegistrationRequestsScreenState extends State<RegistrationRequestsScreen> {
  List<RegistrationRequest> _requests = [];
  List<Department> _depts = [];
  List<Shift> _shifts = [];
  List<PermissionDefinition> _permDefs = [];
  bool _loading = true;
  String? _error;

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
      final reqs = await widget.api.getRegistrationRequests();
      final depts = await widget.api.getDepartments();
      final shifts = await widget.api.getShifts();
      final defs = await widget.api.getPermissionDefinitions();
      if (!mounted) return;
      setState(() {
        _requests = reqs;
        _depts = depts;
        _shifts = shifts;
        _permDefs = defs;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openApproveSheet(RegistrationRequest req) async {
    int? deptId = req.requestedDepartmentId ?? _depts.firstOrNull?.id;
    int? shiftId = _shifts.firstOrNull?.id;
    String role = 'agent';
    final perms = <String, bool>{
      for (final d in _permDefs) d.key: d.key == 'accept_reject_tasks' || d.key == 'manage_internal_requests',
    };
    final noteCtrl = TextEditingController();
    bool submitting = false;
    String? sheetError;

    final ok = await showModalBottomSheet<bool>(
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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'موافقة وتحديد صلاحيات: ${req.fullName}',
                  style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  decoration: const InputDecoration(labelText: 'الدور الوظيفي'),
                  items: const [
                    DropdownMenuItem(value: 'agent', child: Text('موظف / فني / محاسب')),
                    DropdownMenuItem(value: 'supervisor', child: Text('مشرف فريق')),
                    DropdownMenuItem(value: 'admin', child: Text('مدير نظام')),
                    DropdownMenuItem(value: 'client', child: Text('عميل')),
                  ],
                  onChanged: (v) => setS(() => role = v ?? 'agent'),
                ),
                const SizedBox(height: 10),
                if (role != 'client' && _depts.isNotEmpty)
                  DropdownButtonFormField<int?>(
                    initialValue: deptId,
                    decoration: const InputDecoration(labelText: 'القسم'),
                    items: _depts
                        .map((d) => DropdownMenuItem<int?>(value: d.id, child: Text(d.name)))
                        .toList(),
                    onChanged: (v) => setS(() => deptId = v),
                  ),
                if (role != 'client' && _shifts.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    initialValue: shiftId,
                    decoration: const InputDecoration(labelText: 'الوردية'),
                    items: _shifts
                        .map((s) => DropdownMenuItem<int?>(value: s.id, child: Text('${s.name} (${s.startTime} - ${s.endTime})')))
                        .toList(),
                    onChanged: (v) => setS(() => shiftId = v),
                  ),
                ],
                if (role != 'client') ...[
                  const SizedBox(height: 10),
                  const Text('الصلاحيات الممنوحة:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                  ..._permDefs.map((def) => SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(def.label, style: const TextStyle(fontSize: 13)),
                        value: role == 'admin' && def.key != 'approve_registrations' ? true : (perms[def.key] ?? false),
                        onChanged: (role == 'admin' && def.key != 'approve_registrations')
                            ? null
                            : (v) => setS(() => perms[def.key] = v),
                      )),
                ],
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'ملاحظة الإدارة (اختياري)'),
                ),
                if (sheetError != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.dangerSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(sheetError!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                  onPressed: submitting
                      ? null
                      : () async {
                          setS(() {
                            submitting = true;
                            sheetError = null;
                          });
                          try {
                            final msg = await widget.api.reviewRegistrationRequest(
                              req.id,
                              decision: 'approve',
                              role: role,
                              departmentId: role == 'client' ? null : deptId,
                              shiftId: role == 'client' ? null : shiftId,
                              permissions: role == 'client' ? const {} : perms,
                              reviewNote: noteCtrl.text.trim(),
                            );
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(content: Text(msg), backgroundColor: AppColors.success),
                              );
                              Navigator.pop(ctx, true);
                            }
                          } catch (e) {
                            setS(() {
                              submitting = false;
                              sheetError = e.toString();
                            });
                          }
                        },
                  icon: submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_circle_outline_rounded),
                  label: Text(submitting ? 'جاري اعتماد الطلب...' : 'اعتماد الطلب وتفعيل الحساب'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) _load();
  }

  Future<void> _reject(RegistrationRequest req) async {
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('رفض طلب ${req.fullName}'),
        content: TextField(
          controller: noteCtrl,
          decoration: const InputDecoration(labelText: 'سبب الرفض (اختياري)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تأكيد الرفض'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        final msg = await widget.api.reviewRegistrationRequest(
          req.id,
          decision: 'reject',
          reviewNote: noteCtrl.text.trim(),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: AppColors.success),
        );
        _load();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('طلبات تسجيل الحسابات الجديدة'),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ErrorBanner(message: _error!, onRetry: _load)
              : _requests.isEmpty
                  ? const EmptyState(
                      icon: Icons.person_add_disabled_outlined,
                      message: 'لا توجد طلبات تسجيل جديدة حالياً',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: _requests.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final r = _requests[idx];
                        final isPending = r.status == 'pending';
                        final color = isPending
                            ? AppColors.warning
                            : r.status == 'approved'
                                ? AppColors.success
                                : AppColors.danger;
                        final statusLabel = isPending
                            ? 'بانتظار الموافقة'
                            : r.status == 'approved'
                                ? 'مقبول ومفعّل'
                                : 'مرفوض';
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(r.fullName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                                    ),
                                    StatusBadge(label: statusLabel, color: color, backgroundColor: color.withValues(alpha: 0.14)),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text('${r.email}  •  ${r.phone}', style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                                if (r.jobTitle.isNotEmpty)
                                  Text('الوظيفة المطلوبة: ${r.jobTitle}', style: const TextStyle(fontSize: 13)),
                                if (r.requestedDepartmentName != null)
                                  Text('القسم المقترح: ${r.requestedDepartmentName}', style: const TextStyle(fontSize: 13)),
                                if (r.note.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text('ملاحظة: ${r.note}', style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
                                  ),
                                if (isPending) ...[
                                  const Divider(height: 18),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton.icon(
                                          style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                                          onPressed: () => _openApproveSheet(r),
                                          icon: const Icon(Icons.check_rounded, size: 18),
                                          label: const Text('موافقة وتحديد الصلاحيات'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      OutlinedButton(
                                        onPressed: () => _reject(r),
                                        child: const Text('رفض', style: TextStyle(color: AppColors.danger)),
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
