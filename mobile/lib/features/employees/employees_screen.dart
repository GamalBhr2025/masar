import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import 'employee_detail_screen.dart';

class EmployeesScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;

  const EmployeesScreen({
    super.key,
    required this.api,
    required this.currentUser,
  });

  @override
  State<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends State<EmployeesScreen> {
  List<Employee> _employees = [];
  List<Department> _departments = [];
  List<Shift> _shifts = [];
  int? _selectedDeptId;
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final depts = await widget.api.getDepartments();
      final shifts = await widget.api.getShifts();
      final emps = await widget.api.getEmployees(
        departmentId: _selectedDeptId,
        search: _searchCtrl.text,
      );
      if (!mounted) return;
      setState(() {
        _departments = depts;
        _shifts = shifts;
        _employees = emps;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openAddEmployee() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddEmployeeSheet(
        api: widget.api,
        departments: _departments,
        shifts: _shifts,
        currentUser: widget.currentUser,
      ),
    );
    if (ok == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final managerIds = _departments.map((d) => d.managerId).whereType<int>().toSet();

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _searchCtrl,
              onSubmitted: (_) => _load(),
              decoration: InputDecoration(
                hintText: 'ابحث بالاسم أو الكود أو المسمى الوظيفي...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  onPressed: () {
                    _searchCtrl.clear();
                    _load();
                  },
                  icon: const Icon(Icons.clear_rounded),
                ),
              ),
            ),
          ),
          if (_departments.isNotEmpty)
            SizedBox(
              height: 52,
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                scrollDirection: Axis.horizontal,
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      label: const Text('كل الأقسام'),
                      selected: _selectedDeptId == null,
                      onSelected: (_) {
                        setState(() => _selectedDeptId = null);
                        _load();
                      },
                    ),
                  ),
                  ..._departments.map(
                    (d) => Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text('${d.name} (${d.employeeCount})'),
                        selected: _selectedDeptId == d.id,
                        onSelected: (_) {
                          setState(() => _selectedDeptId = d.id);
                          _load();
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _loading && _employees.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : _error != null && _employees.isEmpty
                    ? ErrorBanner(message: _error!, onRetry: _load)
                    : _employees.isEmpty
                        ? const EmptyState(icon: Icons.person_search_outlined, message: 'لا يوجد موظفون مطابقون للبحث')
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 90),
                              itemCount: _employees.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (_, idx) {
                                final e = _employees[idx];
                                final isDeptMgr = managerIds.contains(e.id);
                                return Card(
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () async {
                                      await Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => EmployeeDetailScreen(
                                            api: widget.api,
                                            employee: e,
                                            currentUser: widget.currentUser,
                                            departments: _departments,
                                            shifts: _shifts,
                                            isDepartmentManager: isDeptMgr,
                                          ),
                                        ),
                                      );
                                      _load();
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Row(
                                        children: [
                                          EmployeeAvatar(
                                            name: e.fullName,
                                            hexColor: e.avatarColor,
                                            radius: 24,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        e.fullName,
                                                        style: const TextStyle(
                                                          fontWeight: FontWeight.w700,
                                                          fontSize: 15,
                                                        ),
                                                      ),
                                                    ),
                                                    StatusBadge(
                                                      label: MasarLabels.role(e.role),
                                                      color: MasarLabels.roleColor(e.role),
                                                      backgroundColor: MasarLabels.roleBg(e.role),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  '${e.jobTitle} • ${e.departmentName ?? "بدون قسم"}',
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    color: AppColors.textSecondary,
                                                  ),
                                                ),
                                                const SizedBox(height: 6),
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 4,
                                                  crossAxisAlignment: WrapCrossAlignment.center,
                                                  children: [
                                                    Text(
                                                      e.employeeCode,
                                                      style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                                                    ),
                                                    if (isDeptMgr)
                                                      const StatusBadge(
                                                        label: 'مدير قسم',
                                                        color: AppColors.warning,
                                                        backgroundColor: AppColors.warningSoft,
                                                      ),
                                                    Text(
                                                      '${e.activeTickets} مهام نشطة',
                                                      style: const TextStyle(
                                                        fontSize: 11.5,
                                                        color: AppColors.primary,
                                                        fontWeight: FontWeight.w600,
                                                      ),
                                                    ),
                                                    Text(
                                                      MasarLabels.employeeStatus(e.status),
                                                      style: TextStyle(
                                                        fontSize: 11.5,
                                                        color: e.status == 'active'
                                                            ? AppColors.success
                                                            : AppColors.warning,
                                                        fontWeight: FontWeight.w600,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                          const Icon(Icons.chevron_left_rounded, color: AppColors.textMuted),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
      floatingActionButton: widget.currentUser.isManager || widget.currentUser.can('manage_employees')
          ? FloatingActionButton.extended(
              onPressed: _openAddEmployee,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('إضافة موظف'),
            )
          : null,
    );
  }
}

class _AddEmployeeSheet extends StatefulWidget {
  final MasarApiClient api;
  final List<Department> departments;
  final List<Shift> shifts;
  final Employee currentUser;

  const _AddEmployeeSheet({
    required this.api,
    required this.departments,
    required this.shifts,
    required this.currentUser,
  });

  @override
  State<_AddEmployeeSheet> createState() => _AddEmployeeSheetState();
}

class _AddEmployeeSheetState extends State<_AddEmployeeSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _titleCtrl = TextEditingController(text: 'فني دعم فني');
  String _role = 'agent';
  late int? _deptId = widget.departments.isNotEmpty ? widget.departments.first.id : null;
  late int? _shiftId = widget.shifts.isNotEmpty ? widget.shifts.first.id : null;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.api.createEmployee({
        'full_name': _nameCtrl.text.trim(),
        'email': _emailCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
        'job_title': _titleCtrl.text.trim(),
        'role': _role,
        'department_id': _deptId,
        'shift_id': _shiftId,
      });
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final roles = widget.currentUser.role == 'admin'
        ? ['agent', 'supervisor', 'admin']
        : ['agent', 'supervisor'];
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        left: 16,
        right: 16,
        top: 16,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('إضافة موظف جديد', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'الاسم الكامل'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'أدخل الاسم الكامل' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _emailCtrl,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
                validator: (v) => (v == null || !v.contains('@')) ? 'بريد غير صالح' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: 'المسمى الوظيفي'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _phoneCtrl,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'رقم الجوال'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: 'الدور والصلاحية'),
                items: roles
                    .map((r) => DropdownMenuItem(value: r, child: Text(MasarLabels.role(r))))
                    .toList(),
                onChanged: (v) => setState(() => _role = v ?? 'agent'),
              ),
              if (widget.departments.isNotEmpty) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: _deptId,
                  decoration: const InputDecoration(labelText: 'القسم'),
                  items: widget.departments
                      .map((d) => DropdownMenuItem<int?>(value: d.id, child: Text(d.name)))
                      .toList(),
                  onChanged: (v) => setState(() => _deptId = v),
                ),
              ],
              if (widget.shifts.isNotEmpty) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: _shiftId,
                  decoration: const InputDecoration(labelText: 'الوردية'),
                  items: widget.shifts
                      .map((s) => DropdownMenuItem<int?>(value: s.id, child: Text(s.name)))
                      .toList(),
                  onChanged: (v) => setState(() => _shiftId = v),
                ),
              ],
              const SizedBox(height: 14),
              const Text(
                'كلمة المرور الافتراضية للموظف الجديد: Masar@2026',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving ? const CircularProgressIndicator(color: Colors.white) : const Text('حفظ بيانات الموظف'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
