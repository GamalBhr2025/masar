import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class DepartmentsScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final int initialTab;

  const DepartmentsScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.initialTab = 0,
  });

  @override
  State<DepartmentsScreen> createState() => _DepartmentsScreenState();
}

class _DepartmentsScreenState extends State<DepartmentsScreen> {
  List<Department> _depts = [];
  List<Employee> _employees = [];
  List<InternalRequest> _requests = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final depts = await widget.api.getDepartments();
      final emps = await widget.api.getEmployees();
      final reqs = await widget.api.getInternalRequests();
      if (!mounted) return;
      setState(() {
        _depts = depts;
        _employees = emps;
        _requests = reqs;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _changeManager(Department d) async {
    int? mgrId = d.managerId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('تعيين مدير لقسم ${d.name}'),
          content: DropdownButtonFormField<int?>(
            initialValue: mgrId,
            decoration: const InputDecoration(labelText: 'مدير القسم'),
            items: _employees
                .map((e) => DropdownMenuItem<int?>(value: e.id, child: Text(e.fullName)))
                .toList(),
            onChanged: (v) => setS(() => mgrId = v),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (ok == true) {
      await widget.api.updateDepartmentManager(d.id, mgrId);
      _load();
    }
  }

  String _homeScreenLabel(String v) {
    switch (v) {
      case 'attendance':
        return 'حضور وانصراف جميع المستخدمين';
      case 'tasks':
        return 'المهام اليومية';
      case 'map':
        return 'خريطة تتبع الفنيين';
      case 'requests':
        return 'طلبات الأقسام';
      default:
        return 'الافتراضي حسب الدور';
    }
  }

  Future<void> _editDepartmentSettings(Department d) async {
    DepartmentSettings draft = d.settings;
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
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'إعدادات قسم ${d.name}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                const Text(
                  'تُطبق هذه الإعدادات والصلاحيات تلقائياً على جميع الموظفين المرتبطين بهذا القسم.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: draft.homeScreen,
                  decoration: const InputDecoration(labelText: 'الشاشة الرئيسية للقسم'),
                  items: ['default', 'attendance', 'tasks', 'map', 'requests']
                      .map((v) => DropdownMenuItem(value: v, child: Text(_homeScreenLabel(v))))
                      .toList(),
                  onChanged: (v) => setS(() => draft = draft.copyWith(homeScreen: v ?? 'default')),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('الاطلاع على حضور وانصراف جميع المستخدمين'),
                  value: draft.viewAllAttendance,
                  onChanged: (v) => setS(() => draft = draft.copyWith(viewAllAttendance: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('مراجعة والموافقة/الرفض على الحضور خارج النطاق'),
                  value: draft.approveOutsideAttendance,
                  onChanged: (v) => setS(() => draft = draft.copyWith(approveOutsideAttendance: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('إظهار تبويب الإجازات والأذونات'),
                  value: draft.showLeaves,
                  onChanged: (v) => setS(() => draft = draft.copyWith(showLeaves: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('اعتماد ورفض طلبات الإجازة'),
                  value: draft.approveLeaves,
                  onChanged: (v) => setS(() => draft = draft.copyWith(approveLeaves: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('عرض خريطة تحركات الفنيين'),
                  value: draft.viewMap,
                  onChanged: (v) => setS(() => draft = draft.copyWith(viewMap: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('الاطلاع على سجل نقاط ومسار تحركات الفنيين'),
                  value: draft.viewTaskRoutes,
                  onChanged: (v) => setS(() => draft = draft.copyWith(viewTaskRoutes: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('إنشاء وتحويل المهام'),
                  value: draft.manageTasks,
                  onChanged: (v) => setS(() => draft = draft.copyWith(manageTasks: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('عرض تقييمات الفنيين'),
                  value: draft.viewEvaluations,
                  onChanged: (v) => setS(() => draft = draft.copyWith(viewEvaluations: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('إدارة الطلبات الداخلية بين الأقسام'),
                  value: draft.manageInternalRequests,
                  onChanged: (v) => setS(() => draft = draft.copyWith(manageInternalRequests: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('إدارة بيانات الموظفين'),
                  value: draft.manageEmployees,
                  onChanged: (v) => setS(() => draft = draft.copyWith(manageEmployees: v)),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    await widget.api.saveDepartmentSettings(d.id, draft);
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  },
                  child: const Text('حفظ إعدادات القسم'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حفظ إعدادات قسم ${d.name} وتطبيقها على موظفيه')),
      );
      _load();
    }
  }

  Future<void> _createDept() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    int? mgrId = _employees.firstOrNull?.id;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + 16, left: 16, right: 16, top: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('إضافة قسم جديد', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم القسم')),
              const SizedBox(height: 10),
              TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'وصف القسم')),
              const SizedBox(height: 10),
              DropdownButtonFormField<int?>(
                initialValue: mgrId,
                decoration: const InputDecoration(labelText: 'مدير القسم'),
                items: _employees.map((e) => DropdownMenuItem<int?>(value: e.id, child: Text(e.fullName))).toList(),
                onChanged: (v) => setS(() => mgrId = v),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () async {
                  if (nameCtrl.text.trim().isEmpty) return;
                  await widget.api.createDepartment(
                    name: nameCtrl.text.trim(),
                    description: descCtrl.text.trim(),
                    managerId: mgrId,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                },
                child: const Text('حفظ القسم'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true) _load();
  }

  Future<void> _createRequest() async {
    if (_depts.length < 2) return;
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    int fromId = widget.currentUser.departmentId ?? _depts.first.id;
    int toId = _depts.firstWhere((d) => d.id != fromId, orElse: () => _depts.last).id;
    String type = 'spare_part';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + 16, left: 16, right: 16, top: 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('إنشاء طلب داخلي بين الأقسام', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'عنوان الطلب (مثال: قطعة غيار)')),
                const SizedBox(height: 10),
                TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'تفاصيل الطلب')),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'نوع الطلب'),
                  items: ['spare_part', 'equipment', 'support', 'approval']
                      .map((t) => DropdownMenuItem(value: t, child: Text(MasarLabels.requestType(t))))
                      .toList(),
                  onChanged: (v) => setS(() => type = v ?? 'spare_part'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: fromId,
                  decoration: const InputDecoration(labelText: 'من قسم'),
                  items: _depts.map((d) => DropdownMenuItem(value: d.id, child: Text(d.name))).toList(),
                  onChanged: (v) => setS(() => fromId = v ?? fromId),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: toId,
                  decoration: const InputDecoration(labelText: 'إلى قسم'),
                  items: _depts.map((d) => DropdownMenuItem(value: d.id, child: Text(d.name))).toList(),
                  onChanged: (v) => setS(() => toId = v ?? toId),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () async {
                    if (titleCtrl.text.trim().isEmpty) return;
                    await widget.api.createInternalRequest({
                      'title': titleCtrl.text.trim(),
                      'description': descCtrl.text.trim().isEmpty ? titleCtrl.text.trim() : descCtrl.text.trim(),
                      'request_type': type,
                      'from_department_id': fromId,
                      'to_department_id': toId,
                    });
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  },
                  child: const Text('إرسال الطلب الداخلي'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) _load();
  }

  Future<void> _transferRequest(InternalRequest req) async {
    int? targetId = _depts.where((d) => d.id != req.toDepartmentId).firstOrNull?.id;
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('تحويل الطلب ${req.requestNumber} لقسم آخر'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int?>(
                initialValue: targetId,
                decoration: const InputDecoration(labelText: 'القسم المستهدف'),
                items: _depts.map((d) => DropdownMenuItem<int?>(value: d.id, child: Text(d.name))).toList(),
                onChanged: (v) => setS(() => targetId = v),
              ),
              const SizedBox(height: 10),
              TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'سبب التحويل')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تحويل')),
          ],
        ),
      ),
    );
    if (ok == true && targetId != null) {
      await widget.api.transferInternalRequest(req.id, targetId!, reason: reasonCtrl.text.trim());
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      initialIndex: widget.initialTab,
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الأقسام والطلبات الداخلية'),
          bottom: const TabBar(
            labelColor: AppColors.primary,
            indicatorColor: AppColors.primary,
            tabs: [
              Tab(text: 'الأقسام ومديروها', icon: Icon(Icons.apartment_rounded, size: 19)),
              Tab(text: 'طلبات الأقسام', icon: Icon(Icons.swap_horiz_rounded, size: 19)),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  Scaffold(
                    body: RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
                        itemCount: _depts.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final d = _depts[idx];
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(child: Text(d.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                                      StatusBadge(
                                        label: '${d.employeeCount} موظف',
                                        color: AppColors.primary,
                                        backgroundColor: AppColors.primarySoft,
                                      ),
                                    ],
                                  ),
                                  if (d.description.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(d.description, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                                  ],
                                  const Divider(height: 18),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'مدير القسم: ${d.managerName ?? "غير محدد"}',
                                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                                        ),
                                      ),
                                      if (widget.currentUser.can('manage_departments'))
                                        TextButton(onPressed: () => _changeManager(d), child: const Text('تغيير المدير')),
                                    ],
                                  ),
                                  if (d.settings.homeScreen != 'default' || d.settings.viewAllAttendance) ...[
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        if (d.settings.homeScreen != 'default')
                                          StatusBadge(
                                            label: 'الرئيسية: ${_homeScreenLabel(d.settings.homeScreen)}',
                                            color: AppColors.secondary,
                                            backgroundColor: AppColors.secondary.withValues(alpha: 0.12),
                                          ),
                                        if (d.settings.viewAllAttendance)
                                          const StatusBadge(
                                            label: 'يرى حضور الجميع',
                                            color: AppColors.success,
                                            backgroundColor: AppColors.successSoft,
                                          ),
                                      ],
                                    ),
                                  ],
                                  if (widget.currentUser.role == 'admin') ...[
                                    const SizedBox(height: 8),
                                    Align(
                                      alignment: AlignmentDirectional.centerStart,
                                      child: OutlinedButton.icon(
                                        onPressed: () => _editDepartmentSettings(d),
                                        icon: const Icon(Icons.tune_rounded, size: 17),
                                        label: const Text('إعدادات القسم'),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    floatingActionButton: widget.currentUser.can('manage_departments')
                        ? FloatingActionButton.extended(
                            onPressed: _createDept,
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            icon: const Icon(Icons.add_business_outlined),
                            label: const Text('قسم جديد'),
                          )
                        : null,
                  ),
                  Scaffold(
                    body: RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
                        itemCount: _requests.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final r = _requests[idx];
                          final c = MasarLabels.requestStatusColor(r.status);
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('${r.requestNumber} • ${MasarLabels.requestType(r.requestType)}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                                      StatusBadge(label: MasarLabels.requestStatus(r.status), color: c, backgroundColor: c.withValues(alpha: 0.14)),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(r.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                  const SizedBox(height: 4),
                                  Text(r.description, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                                  const SizedBox(height: 8),
                                  Text('من: ${r.fromDepartmentName}  ←  إلى: ${r.toDepartmentName}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.primaryDark)),
                                  if (r.transferHistory.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        'آخر تحويل: ${r.transferHistory.last.from} ← ${r.transferHistory.last.to} (${r.transferHistory.last.reason})',
                                        style: const TextStyle(fontSize: 12, color: AppColors.purple),
                                      ),
                                    ),
                                  if (widget.currentUser.can('manage_internal_requests')) ...[
                                    const Divider(height: 18),
                                    Wrap(
                                      spacing: 8,
                                      children: [
                                        OutlinedButton.icon(
                                          onPressed: () => _transferRequest(r),
                                          icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                                          label: const Text('تحويل لقسم'),
                                        ),
                                        if (r.status != 'fulfilled')
                                          FilledButton.icon(
                                            style: FilledButton.styleFrom(backgroundColor: AppColors.success, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8)),
                                            onPressed: () async {
                                              await widget.api.updateInternalRequestStatus(r.id, 'fulfilled');
                                              _load();
                                            },
                                            icon: const Icon(Icons.check_rounded, size: 17),
                                            label: const Text('تم التنفيذ'),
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
                    ),
                    floatingActionButton: FloatingActionButton.extended(
                      onPressed: _createRequest,
                      backgroundColor: AppColors.secondary,
                      foregroundColor: Colors.white,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('طلب داخلي'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
