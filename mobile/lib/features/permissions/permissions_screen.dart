import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class PermissionsScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final int? initialEmployeeId;

  const PermissionsScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.initialEmployeeId,
  });

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> {
  List<Employee> _employees = [];
  List<PermissionDefinition> _defs = [];
  Employee? _selected;
  Map<String, bool> _draft = {};
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final emps = await widget.api.getEmployees();
      final defs = await widget.api.getPermissionDefinitions();
      if (!mounted) return;
      final first = widget.initialEmployeeId != null
          ? emps.firstWhere(
              (e) => e.id == widget.initialEmployeeId,
              orElse: () => emps.first,
            )
          : emps.firstWhere((e) => e.role != 'admin', orElse: () => emps.first);
      setState(() {
        _employees = emps;
        _defs = defs;
        _selected = first;
        _draft = Map<String, bool>.from(first.permissions);
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _pick(Employee e) {
    setState(() {
      _selected = e;
      _draft = Map<String, bool>.from(e.permissions);
    });
  }

  Future<void> _save() async {
    final s = _selected;
    if (s == null) return;
    setState(() => _saving = true);
    try {
      final updated = await widget.api.updateEmployeePermissions(s.id, _draft);
      if (!mounted) return;
      final idx = _employees.indexWhere((e) => e.id == updated.id);
      if (idx >= 0) _employees[idx] = updated;
      setState(() => _selected = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حفظ صلاحيات ${updated.fullName} بنجاح')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إدارة صلاحيات الموظفين')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                SizedBox(
                  height: 68,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    scrollDirection: Axis.horizontal,
                    itemCount: _employees.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, idx) {
                      final e = _employees[idx];
                      final isSel = _selected?.id == e.id;
                      return ChoiceChip(
                        avatar: EmployeeAvatar(name: e.fullName, hexColor: e.avatarColor, radius: 12),
                        label: Text(e.fullName),
                        selected: isSel,
                        onSelected: (_) => _pick(e),
                      );
                    },
                  ),
                ),
                if (_selected != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Card(
                      color: AppColors.primarySoft.withValues(alpha: 0.45),
                      child: ListTile(
                        leading: EmployeeAvatar(name: _selected!.fullName, hexColor: _selected!.avatarColor),
                        title: Text(_selected!.fullName, style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text('${_selected!.jobTitle} • ${MasarLabels.role(_selected!.role)}'),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
                    itemCount: _defs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, idx) {
                      final def = _defs[idx];
                      final val = _draft[def.key] ?? false;
                      return Card(
                        child: SwitchListTile(
                          value: val,
                          activeThumbColor: AppColors.primary,
                          title: Text(def.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                          subtitle: Text('المجموعة: ${def.group}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                          onChanged: widget.currentUser.can('manage_permissions')
                              ? (v) => setState(() => _draft[def.key] = v)
                              : null,
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
      floatingActionButton: widget.currentUser.can('manage_permissions')
          ? FloatingActionButton.extended(
              onPressed: _saving ? null : _save,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.save_rounded),
              label: const Text('حفظ الصلاحيات'),
            )
          : null,
    );
  }
}
