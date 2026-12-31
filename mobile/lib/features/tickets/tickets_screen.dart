import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/map_location_picker.dart';
import 'ticket_detail_screen.dart';

class TicketsScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final bool mineOnly;

  const TicketsScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.mineOnly = false,
  });

  @override
  State<TicketsScreen> createState() => _TicketsScreenState();
}

class _TicketsScreenState extends State<TicketsScreen> {
  List<Ticket> _tickets = [];
  List<Employee> _employees = [];
  String _selectedStatus = '';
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
      final tickets = await widget.api.getTickets(
        status: _selectedStatus,
        search: _searchCtrl.text,
        mine: widget.mineOnly,
      );
      if (!mounted) return;
      setState(() => _tickets = tickets);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openCreateModal() async {
    if (_employees.isEmpty) {
      try {
        _employees = await widget.api.getEmployees();
      } catch (_) {}
    }
    if (!mounted) return;
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CreateTicketSheet(api: widget.api, employees: _employees),
    );
    if (created == true) {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final filters = [
      ('', 'الكل'),
      ('open', 'مفتوحة'),
      ('in_progress', 'قيد المعالجة'),
      ('waiting', 'بانتظار رد'),
      ('resolved', 'تم الحل'),
    ];

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              onSubmitted: (_) => _load(),
              decoration: InputDecoration(
                hintText: 'ابحث برقم التذكرة أو العنوان أو مقدم الطلب...',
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
          SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: filters.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final (value, label) = filters[idx];
                return ChoiceChip(
                  label: Text(label),
                  selected: _selectedStatus == value,
                  onSelected: (_) {
                    setState(() => _selectedStatus = value);
                    _load();
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading && _tickets.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : _error != null && _tickets.isEmpty
                    ? ErrorBanner(message: _error!, onRetry: _load)
                    : _tickets.isEmpty
                        ? const EmptyState(
                            icon: Icons.confirmation_number_outlined,
                            message: 'لا توجد تذاكر مطابقة للتصفية الحالية',
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                              itemCount: _tickets.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (_, idx) {
                                final t = _tickets[idx];
                                return _TicketCard(
                                  ticket: t,
                                  onTap: () async {
                                    await Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => TicketDetailScreen(
                                          api: widget.api,
                                          ticketId: t.id,
                                          currentUser: widget.currentUser,
                                        ),
                                      ),
                                    );
                                    _load();
                                  },
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
      floatingActionButton: (widget.currentUser.isManager || widget.currentUser.can('manage_tasks'))
          ? FloatingActionButton.extended(
              onPressed: _openCreateModal,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('تذكرة جديدة'),
            )
          : null,
    );
  }
}

class _TicketCard extends StatelessWidget {
  final Ticket ticket;
  final VoidCallback onTap;

  const _TicketCard({required this.ticket, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pColor = MasarLabels.priorityColor(ticket.priority);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: [
            Container(width: 5, height: 112, color: pColor),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${ticket.ticketNumber} • ${ticket.category}',
                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                        ),
                        StatusBadge(
                          label: MasarLabels.slaState(ticket.slaState),
                          color: MasarLabels.slaColor(ticket.slaState),
                          backgroundColor: MasarLabels.slaColor(ticket.slaState).withValues(alpha: 0.12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      ticket.title,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        StatusBadge(
                          label: MasarLabels.priority(ticket.priority),
                          color: pColor,
                          backgroundColor: MasarLabels.priorityBg(ticket.priority),
                        ),
                        const SizedBox(width: 6),
                        StatusBadge(
                          label: MasarLabels.fieldStatus(ticket.fieldStatus),
                          color: MasarLabels.fieldStatusColor(ticket.fieldStatus),
                          backgroundColor: MasarLabels.fieldStatusBg(ticket.fieldStatus),
                        ),
                        const Spacer(),
                        if (ticket.assigneeName != null) ...[
                          EmployeeAvatar(
                            name: ticket.assigneeName!,
                            hexColor: ticket.assigneeColor,
                            radius: 12,
                          ),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          ticket.assigneeName == null
                              ? 'غير مسندة'
                              : ticket.assistants.isEmpty
                                  ? ticket.assigneeName!
                                  : '${ticket.assigneeName!} (+${ticket.assistants.length})',
                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        ),
                      ],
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

class _CreateTicketSheet extends StatefulWidget {
  final MasarApiClient api;
  final List<Employee> employees;

  const _CreateTicketSheet({required this.api, required this.employees});

  @override
  State<_CreateTicketSheet> createState() => _CreateTicketSheetState();
}

class _CreateTicketSheetState extends State<_CreateTicketSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _requesterCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _expectedCtrl = TextEditingController(text: '60');
  String _category = 'دعم تقني';
  String _priority = 'medium';
  final List<int> _selectedTechIds = [];
  int? _leaderId;
  final Map<int, TextEditingController> _subTitleCtrls = {};
  final Map<int, TextEditingController> _subItemsCtrls = {};
  LatLng? _pickedLocation;
  bool _saving = false;

  TextEditingController _titleCtrlFor(int id) =>
      _subTitleCtrls.putIfAbsent(id, () => TextEditingController());
  TextEditingController _itemsCtrlFor(int id) =>
      _subItemsCtrls.putIfAbsent(id, () => TextEditingController());

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _requesterCtrl.dispose();
    _addressCtrl.dispose();
    _expectedCtrl.dispose();
    for (final c in _subTitleCtrls.values) {
      c.dispose();
    }
    for (final c in _subItemsCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickOnMap() async {
    final res = await showMapLocationPicker(context, initialPoint: _pickedLocation);
    if (res != null && mounted) {
      setState(() => _pickedLocation = res);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final primaryId = _selectedTechIds.isNotEmpty ? _selectedTechIds.first : null;
      final assistantIds = _selectedTechIds.length > 1 ? _selectedTechIds.sublist(1) : <int>[];
      final subtasks = <Map<String, dynamic>>[];
      for (final techId in _selectedTechIds) {
        final t = _subTitleCtrls[techId]?.text.trim() ?? '';
        if (t.isEmpty) continue;
        final items = (_subItemsCtrls[techId]?.text ?? '')
            .split('\n')
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toList();
        subtasks.add({
          'assignee_id': techId,
          'title': t,
          'items': items,
        });
      }
      await widget.api.createTicket({
        'title': _titleCtrl.text.trim(),
        'description': _descCtrl.text.trim(),
        'requester_name': _requesterCtrl.text.trim(),
        'client_address': _addressCtrl.text.trim(),
        'client_lat': _pickedLocation?.latitude,
        'client_lng': _pickedLocation?.longitude,
        'category': _category,
        'priority': _priority,
        'expected_minutes': int.tryParse(_expectedCtrl.text.trim()) ?? 60,
        'assignee_id': primaryId,
        'leader_id': (_leaderId != null && _selectedTechIds.contains(_leaderId)) ? _leaderId : primaryId,
        'assistant_ids': assistantIds,
        if (subtasks.isNotEmpty) 'subtasks': subtasks,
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
    final selectableEmps = widget.employees.where((e) => e.role != 'admin').toList();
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
              const Text('إنشاء مهمة / تذكرة دعم جديدة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: 'عنوان المهمة'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'أدخل عنوان المهمة' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'وصف المشكلة والتفاصيل'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'أدخل وصفاً واضحاً للمشكلة' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _requesterCtrl,
                decoration: const InputDecoration(labelText: 'اسم العميل / مقدّم الطلب'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'أدخل اسم مقدّم الطلب' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _addressCtrl,
                decoration: const InputDecoration(labelText: 'عنوان الموقع / الفرع (اختياري)'),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _pickOnMap,
                    icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                    label: Text(
                      _pickedLocation == null
                          ? 'اختيار الموقع من الخريطة (اختياري)'
                          : 'تم تحديد الموقع (${_pickedLocation!.latitude.toStringAsFixed(4)}, ${_pickedLocation!.longitude.toStringAsFixed(4)})',
                    ),
                  ),
                  if (_pickedLocation != null)
                    TextButton.icon(
                      onPressed: () => setState(() => _pickedLocation = null),
                      icon: const Icon(Icons.close_rounded, size: 16, color: AppColors.danger),
                      label: const Text('إزالة', style: TextStyle(color: AppColors.danger)),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _priority,
                      decoration: const InputDecoration(labelText: 'الأولوية'),
                      items: ['low', 'medium', 'high', 'critical']
                          .map((p) => DropdownMenuItem(value: p, child: Text(MasarLabels.priority(p))))
                          .toList(),
                      onChanged: (v) => setState(() => _priority = v ?? 'medium'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _category,
                      decoration: const InputDecoration(labelText: 'التصنيف'),
                      items: ['دعم تقني', 'شبكات وخوادم', 'أنظمة وتطبيقات', 'أجهزة ومعدات', 'صلاحيات وحسابات']
                          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                          .toList(),
                      onChanged: (v) => setState(() => _category = v ?? 'دعم تقني'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _expectedCtrl,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'الوقت المتوقع للمهمة (بالدقائق)',
                  prefixIcon: Icon(Icons.timer_outlined),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [30, 60, 90, 120, 180]
                    .map((m) => ActionChip(
                          label: Text(m >= 60 ? '${m ~/ 60} س${m % 60 > 0 ? " ${m % 60} د" : ""}' : '$m د'),
                          onPressed: () => setState(() => _expectedCtrl.text = '$m'),
                        ))
                    .toList(),
              ),
              if (selectableEmps.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'اختر الفنيين (${_selectedTechIds.length})',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          if (_selectedTechIds.length == selectableEmps.length) {
                            _selectedTechIds.clear();
                            _leaderId = null;
                          } else {
                            _selectedTechIds
                              ..clear()
                              ..addAll(selectableEmps.map((e) => e.id));
                            _leaderId ??= _selectedTechIds.first;
                          }
                        });
                      },
                      child: Text(
                        _selectedTechIds.length == selectableEmps.length ? 'مسح الكل' : 'اختيار الكل',
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: selectableEmps.map((e) {
                    final selected = _selectedTechIds.contains(e.id);
                    final isLeader = selected && ((_leaderId ?? _selectedTechIds.first) == e.id);
                    return FilterChip(
                      selected: selected,
                      avatar: EmployeeAvatar(name: e.fullName, hexColor: e.avatarColor, radius: 11),
                      label: Text(isLeader ? '${e.fullName} (قائد)' : e.fullName),
                      onSelected: (v) {
                        setState(() {
                          if (v) {
                            if (!_selectedTechIds.contains(e.id)) _selectedTechIds.add(e.id);
                            _leaderId ??= e.id;
                          } else {
                            _selectedTechIds.remove(e.id);
                            if (_leaderId == e.id) {
                              _leaderId = _selectedTechIds.isNotEmpty ? _selectedTechIds.first : null;
                            }
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                if (_selectedTechIds.length > 1) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: _selectedTechIds.contains(_leaderId) ? _leaderId : _selectedTechIds.first,
                    decoration: const InputDecoration(
                      labelText: 'قائد المهمة (المسؤول عن التقرير وقطع الغيار)',
                      prefixIcon: Icon(Icons.star_outline_rounded),
                    ),
                    items: _selectedTechIds.map((tid) {
                      final emp = selectableEmps.where((e) => e.id == tid).firstOrNull;
                      return DropdownMenuItem<int>(
                        value: tid,
                        child: Text(emp?.fullName ?? '#$tid'),
                      );
                    }).toList(),
                    onChanged: (v) => setState(() => _leaderId = v),
                  ),
                ],
                if (_selectedTechIds.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'مهام كل فني (اختياري — تُضاف مباشرةً مع المهمة)',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  ..._selectedTechIds.map((techId) {
                    final emp = selectableEmps.where((e) => e.id == techId).firstOrNull;
                    if (emp == null) return const SizedBox.shrink();
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                EmployeeAvatar(name: emp.fullName, hexColor: emp.avatarColor, radius: 11),
                                const SizedBox(width: 6),
                                Text(emp.fullName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _titleCtrlFor(emp.id),
                              decoration: const InputDecoration(
                                isDense: true,
                                labelText: 'عنوان المهمة الخاصة به',
                              ),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _itemsCtrlFor(emp.id),
                              maxLines: 2,
                              decoration: const InputDecoration(
                                isDense: true,
                                labelText: 'نقاط الفحص (كل نقطة في سطر)',
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ],
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving ? const CircularProgressIndicator(color: Colors.white) : const Text('حفظ وإرسال المهمة'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
