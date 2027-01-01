import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/map_location_picker.dart';
import '../../core/widgets/voice_input_button.dart';
import 'task_parts_section.dart';
import 'task_time_report_card.dart';

class TicketDetailScreen extends StatefulWidget {
  final MasarApiClient api;
  final int ticketId;
  final Employee currentUser;

  const TicketDetailScreen({
    super.key,
    required this.api,
    required this.ticketId,
    required this.currentUser,
  });

  @override
  State<TicketDetailScreen> createState() => _TicketDetailScreenState();
}

class _TicketDetailScreenState extends State<TicketDetailScreen> {
  Ticket? _ticket;
  List<TicketNote> _notes = [];
  List<TaskReport> _reports = [];
  List<TaskRejection> _rejections = [];
  List<TaskSubtask> _subtasks = [];
  List<Employee> _employees = [];
  bool _loading = true;
  bool _sending = false;
  bool _isInternal = true;
  String? _error;
  final _noteCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (ticket, notes, reports, rejs, subtasks) = await widget.api.getTicketDetail(widget.ticketId);
      final emps = await widget.api.getEmployees();
      if (!mounted) return;
      setState(() {
        _ticket = ticket;
        _notes = notes;
        _reports = reports;
        _rejections = rejs;
        _subtasks = subtasks;
        _employees = emps;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showEditTicketSheet() async {
    final t = _ticket;
    if (t == null) return;
    final titleCtrl = TextEditingController(text: t.title);
    final descCtrl = TextEditingController(text: t.description);
    final reqCtrl = TextEditingController(text: t.requesterName);
    final addrCtrl = TextEditingController(text: t.clientAddress);
    String priority = t.priority;
    String category = t.category;
    final selectedTechs = <int>[
      if (t.assigneeId != null) t.assigneeId!,
      ...t.assistantIds,
    ];
    final selectableEmps = _employees.where((e) => e.role != 'admin').toList();

    final saved = await showModalBottomSheet<bool>(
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
                const Text('تعديل بيانات المهمة والفنيين', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'عنوان المهمة')),
                const SizedBox(height: 10),
                TextField(controller: descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'الوصف')),
                const SizedBox(height: 10),
                TextField(controller: reqCtrl, decoration: const InputDecoration(labelText: 'اسم العميل / مقدم الطلب')),
                const SizedBox(height: 10),
                TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'العنوان')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: priority,
                        decoration: const InputDecoration(labelText: 'الأولوية'),
                        items: ['low', 'medium', 'high', 'critical']
                            .map((p) => DropdownMenuItem(value: p, child: Text(MasarLabels.priority(p))))
                            .toList(),
                        onChanged: (v) => setS(() => priority = v ?? priority),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: ['دعم تقني', 'شبكات وخوادم', 'أنظمة وتطبيقات', 'أجهزة ومعدات', 'صلاحيات وحسابات', 'أمن المعلومات']
                                .contains(category)
                            ? category
                            : 'دعم تقني',
                        decoration: const InputDecoration(labelText: 'التصنيف'),
                        items: ['دعم تقني', 'شبكات وخوادم', 'أنظمة وتطبيقات', 'أجهزة ومعدات', 'صلاحيات وحسابات', 'أمن المعلومات']
                            .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                            .toList(),
                        onChanged: (v) => setS(() => category = v ?? category),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('الفنيون المشاركون (${selectedTechs.length})', style: const TextStyle(fontWeight: FontWeight.w700)),
                    TextButton(
                      onPressed: () => setS(() {
                        if (selectedTechs.length == selectableEmps.length) {
                          selectedTechs.clear();
                        } else {
                          selectedTechs
                            ..clear()
                            ..addAll(selectableEmps.map((e) => e.id));
                        }
                      }),
                      child: Text(selectedTechs.length == selectableEmps.length ? 'مسح الكل' : 'اختيار الكل'),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: selectableEmps.map((e) {
                    final sel = selectedTechs.contains(e.id);
                    final isPrimary = sel && selectedTechs.first == e.id;
                    return FilterChip(
                      selected: sel,
                      avatar: EmployeeAvatar(name: e.fullName, hexColor: e.avatarColor, radius: 11),
                      label: Text(isPrimary ? '${e.fullName} (أساسي)' : e.fullName),
                      onSelected: (v) => setS(() {
                        if (v) {
                          if (!selectedTechs.contains(e.id)) selectedTechs.add(e.id);
                        } else {
                          selectedTechs.remove(e.id);
                        }
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () async {
                    if (titleCtrl.text.trim().isEmpty) return;
                    final primaryId = selectedTechs.isNotEmpty ? selectedTechs.first : null;
                    final assistantIds = selectedTechs.length > 1 ? selectedTechs.sublist(1) : <int>[];
                    await widget.api.updateTicket(widget.ticketId, {
                      'title': titleCtrl.text.trim(),
                      'description': descCtrl.text.trim(),
                      'requester_name': reqCtrl.text.trim(),
                      'client_address': addrCtrl.text.trim(),
                      'priority': priority,
                      'category': category,
                      'assignee_id': primaryId,
                      'assistant_ids': assistantIds,
                    });
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  },
                  child: const Text('حفظ التعديلات'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved == true) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث بيانات المهمة بنجاح')));
      _load();
    }
  }

  Future<void> _showCreateSubtaskSheet() async {
    final t = _ticket;
    if (t == null) return;
    final selectableEmps = _employees.where((e) => e.role != 'admin').toList();
    int? assigneeId = t.assigneeId ?? selectableEmps.firstOrNull?.id;
    final titleCtrl = TextEditingController();
    final pointsCtrl = TextEditingController();

    final saved = await showModalBottomSheet<bool>(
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
                const Text('تخصيص مهمة فرعية لفني بنقاط تنفيذ', style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: assigneeId,
                  decoration: const InputDecoration(labelText: 'اختر الفني'),
                  items: selectableEmps
                      .map((e) => DropdownMenuItem<int?>(value: e.id, child: Text(e.fullName)))
                      .toList(),
                  onChanged: (v) => setS(() => assigneeId = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'عنوان المهمة الخاصة بالفني *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: pointsCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'نقاط التنفيذ (كل نقطة في سطر منفصل)',
                    hintText: 'مثال:\nفحص الكابلات\nتحديث النظام\nاختبار التشغيل',
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () async {
                    if (titleCtrl.text.trim().isEmpty) return;
                    final lines = pointsCtrl.text
                        .split('\n')
                        .map((l) => l.trim())
                        .where((l) => l.isNotEmpty)
                        .toList();
                    await widget.api.createSubtask(
                      widget.ticketId,
                      title: titleCtrl.text.trim(),
                      assigneeId: assigneeId,
                      items: lines,
                    );
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  },
                  child: const Text('إضافة المهمة والنقاط'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved == true) _load();
  }

  Future<void> _toggleCheckItem(TaskSubtask st, SubtaskCheckItem item, bool nextDone) async {
    try {
      final updated = await widget.api.updateSubtask(
        widget.ticketId,
        st.id,
        toggleItemId: item.id,
        done: nextDone,
      );
      if (!mounted) return;
      setState(() {
        _subtasks = _subtasks.map((s) => s.id == updated.id ? updated : s).toList();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _selectAllItems(TaskSubtask st, bool markAll) async {
    try {
      final updated = await widget.api.updateSubtask(widget.ticketId, st.id, selectAll: markAll);
      if (!mounted) return;
      setState(() {
        _subtasks = _subtasks.map((s) => s.id == updated.id ? updated : s).toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(markAll ? 'تم تأكيد الانتهاء من جميع نقاط "${st.title}"' : 'تم إلغاء تحديد النقاط'),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _addPointDialog(TaskSubtask st) async {
    final ctrl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة نقطة جديدة'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: 'اكتب النقطة المطلوب تنفيذها...'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('إضافة')),
        ],
      ),
    );
    if (text != null && text.isNotEmpty) {
      final updated = await widget.api.updateSubtask(widget.ticketId, st.id, addItem: text);
      if (!mounted) return;
      setState(() {
        _subtasks = _subtasks.map((s) => s.id == updated.id ? updated : s).toList();
      });
    }
  }

  Future<void> _openRouteViewer() async {
    final t = _ticket;
    if (t == null) return;
    try {
      final logs = await widget.api.getTaskLocationLogs(t.id);
      if (!mounted) return;
      await showTaskRouteSheet(context, ticket: t, logs: logs);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  List<String> _missingReportTechNames() {
    final t = _ticket;
    if (t == null) return [];
    final reportedIds = _reports.map((r) => r.authorId).whereType<int>().toSet();
    final reportedNames = _reports.map((r) => r.authorName).toSet();
    final missing = <String>[];
    if (t.assigneeId != null && !reportedIds.contains(t.assigneeId) && !reportedNames.contains(t.assigneeName)) {
      if (t.assigneeName != null) missing.add(t.assigneeName!);
    }
    for (final a in t.assistants) {
      if (!reportedIds.contains(a.id) && !reportedNames.contains(a.fullName)) {
        missing.add(a.fullName);
      }
    }
    return missing;
  }

  Future<void> _setFieldStatus(String status, {String reason = ''}) async {
    // Gentle reminder ONLY (not a hard block) when closing/completing with missing technician reports
    if (status == 'completed') {
      final missing = _missingReportTechNames();
      if (missing.isNotEmpty && mounted) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('تنبيه: تقارير غير مرفوعة'),
            content: Text(
              'لم يرفع الفنيون التاليون تقريراً بعد: ${missing.join("، ")}.\nهل تريد المتابعة وإنهاء المهمة على أي حال؟',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('متابعة وإنهاء')),
            ],
          ),
        );
        if (proceed != true) return;
      }
    }

    int? returnEtaMinutes;
    if (status == 'returning_to_company') {
      if (!mounted) return;
      final ctrl = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('في طريق العودة للشركة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'سيتم حساب الوقت المتبقي تلقائياً من موقعك الحالي (GPS). يمكنك إدخال وقت تقريبي يدوي اختياري بالدقائق:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'الوقت المتوقع للوصول (دقيقة - اختياري)',
                  hintText: 'مثال: 20',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد التحرك')),
          ],
        ),
      );
      if (confirmed != true) return;
      final parsed = int.tryParse(ctrl.text.trim());
      if (parsed != null && parsed > 0 && parsed <= 600) {
        returnEtaMinutes = parsed;
      }
    }

    double? lat;
    double? lng;
    double? acc;
    const checkpoints = {
      'started_trip',
      'arrived',
      'work_started',
      'paused_later',
      'completed',
      'departed',
      'returning_to_company',
      'returned_to_company',
    };
    if (checkpoints.contains(status)) {
      try {
        final pos = await LocationService.getCurrentPosition();
        lat = pos.lat;
        lng = pos.lng;
        acc = pos.accuracyMeters;
      } catch (_) {
        // Fallback gracefully in offline/test environments
      }
    }

    try {
      final updated = await widget.api.updateFieldStatus(
        widget.ticketId,
        status,
        rejectionReason: reason,
        lat: lat,
        lng: lng,
        accuracyMeters: acc,
        returnEtaMinutes: returnEtaMinutes,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            checkpoints.contains(status) && lat != null
                ? 'حالة المهمة: ${MasarLabels.fieldStatus(status)} (تم حفظ نقطة الموقع ✓)'
                : 'حالة المهمة: ${MasarLabels.fieldStatus(status)}',
          ),
        ),
      );
      setState(() => _ticket = updated);
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _showRejectDialog() async {
    final ctrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رفض المهمة وذكر السبب'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'اكتب سبب الرفض (يظهر للمشرف ويدخل في التقييم)...',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('تأكيد الرفض'),
          ),
        ],
      ),
    );
    if (reason != null && reason.isNotEmpty) {
      _setFieldStatus('rejected', reason: reason);
    }
  }

  Future<void> _showTransferDialog() async {
    int? targetId = _employees.where((e) => e.id != _ticket?.assigneeId && e.role != 'admin').firstOrNull?.id;
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('تحويل المهمة لفني آخر'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int?>(
                initialValue: targetId,
                decoration: const InputDecoration(labelText: 'اختر الفني الجديد'),
                items: _employees
                    .where((e) => e.role != 'admin')
                    .map((e) => DropdownMenuItem<int?>(value: e.id, child: Text(e.fullName)))
                    .toList(),
                onChanged: (v) => setS(() => targetId = v),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(labelText: 'سبب التحويل'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تحويل'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && targetId != null) {
      final updated = await widget.api.transferTicket(widget.ticketId, targetId!, reason: reasonCtrl.text.trim());
      if (!mounted) return;
      setState(() => _ticket = updated);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحويل المهمة بنجاح')));
    }
  }

  Future<void> _showAssistantsDialog() async {
    final selected = Set<int>.from(_ticket?.assistantIds ?? []);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('إرسال فنيين مساعدين'),
          content: SizedBox(
            width: 300,
            child: ListView(
              shrinkWrap: true,
              children: _employees.where((e) => e.id != _ticket?.assigneeId && e.role != 'admin').map((e) {
                return CheckboxListTile(
                  value: selected.contains(e.id),
                  title: Text(e.fullName),
                  subtitle: Text(e.jobTitle, style: const TextStyle(fontSize: 12)),
                  onChanged: (v) => setS(() {
                    if (v == true) {
                      selected.add(e.id);
                    } else {
                      selected.remove(e.id);
                    }
                  }),
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ المساعدين')),
          ],
        ),
      ),
    );
    if (ok == true) {
      final updated = await widget.api.updateAssistants(widget.ticketId, selected.toList());
      if (!mounted) return;
      setState(() => _ticket = updated);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث الفنيين المساعدين')));
    }
  }

  Future<void> _showReportSheet() async {
    final summaryCtrl = TextEditingController();
    final partsCtrl = TextEditingController();
    final recCtrl = TextEditingController();
    final durCtrl = TextEditingController(text: '45');

    List<Map<String, dynamic>> dispatchedParts = [];
    List<Map<String, dynamic>> inventoryItems = [];
    final isMgr = widget.currentUser.isManager;
    final isLeader = _ticket?.assigneeId == widget.currentUser.id;

    try {
      final pRes = await widget.api.getTicketParts(widget.ticketId);
      dispatchedParts = (pRes['parts'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .where((p) =>
              p['return_approved'] != true &&
              (isMgr || isLeader || p['assigned_to'] == null || p['assigned_to'] == widget.currentUser.id))
          .toList();
    } catch (_) {}

    try {
      final iRes = await widget.api.getInventory();
      inventoryItems = (iRes['items'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .where((i) => ((i['quantity'] as num?)?.toInt() ?? 0) > 0)
          .toList();
    } catch (_) {}

    final usedMap = <int, int>{
      for (final p in dispatchedParts) (p['id'] as num).toInt(): ((p['used_qty'] as num?)?.toInt() ?? 0),
    };

    if (!mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          Future<void> quickPickFromInventory() async {
            if (inventoryItems.isEmpty) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(content: Text('لا توجد قطع متاحة برصيد في المخزون حالياً')),
              );
              return;
            }
            int selId = (inventoryItems.first['id'] as num).toInt();
            int qty = 1;
            final picked = await showDialog<bool>(
              context: ctx,
              builder: (dCtx) => StatefulBuilder(
                builder: (dCtx, setD) => AlertDialog(
                  title: const Text('إضافة قطعة من المخزون للتقرير'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<int>(
                        initialValue: selId,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'الصنف من المخزون'),
                        items: inventoryItems
                            .map((it) => DropdownMenuItem<int>(
                                  value: (it['id'] as num).toInt(),
                                  child: Text('${it['name']} (متاح: ${it['quantity']})', overflow: TextOverflow.ellipsis),
                                ))
                            .toList(),
                        onChanged: (v) => setD(() => selId = v ?? selId),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton.outlined(
                            onPressed: qty > 1 ? () => setD(() => qty -= 1) : null,
                            icon: const Icon(Icons.remove_rounded),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text('$qty', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                          ),
                          IconButton.outlined(
                            onPressed: () => setD(() => qty += 1),
                            icon: const Icon(Icons.add_rounded),
                          ),
                        ],
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('إلغاء')),
                    FilledButton(onPressed: () => Navigator.pop(dCtx, true), child: const Text('إضافة للتقرير')),
                  ],
                ),
              ),
            );
            if (picked == true) {
              try {
                final res = await widget.api.dispatchTicketPart(
                  widget.ticketId,
                  inventoryItemId: selId,
                  dispatchedQty: qty,
                  assignedTo: widget.currentUser.id,
                  note: 'مضافة من تقرير المهمة',
                );
                final rows = (res['parts'] as List<dynamic>? ?? [])
                    .map((e) => Map<String, dynamic>.from(e as Map))
                    .where((p) => p['return_approved'] != true)
                    .toList();
                setSheet(() {
                  dispatchedParts = rows;
                  for (final r in rows) {
                    final pid = (r['id'] as num).toInt();
                    usedMap.putIfAbsent(pid, () => (r['dispatched_qty'] as num).toInt());
                  }
                });
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('$e'), backgroundColor: AppColors.danger),
                  );
                }
              }
            }
          }

          return Padding(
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
                  const Text('إعداد تقرير المهمة الميداني', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: summaryCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'ملخص الأعمال المنفذة *',
                      suffixIcon: VoiceInputButton(controller: summaryCtrl),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.build_circle_outlined, color: AppColors.primaryDark, size: 18),
                            const SizedBox(width: 6),
                            const Expanded(
                              child: Text(
                                'قطع الغيار المستخدمة',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: quickPickFromInventory,
                              icon: const Icon(Icons.add_shopping_cart_rounded, size: 16),
                              label: const Text('من المخزون', style: TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                        if (dispatchedParts.isEmpty)
                          const Text(
                            'لا توجد قطع مصروفة بعد — اضغط «من المخزون» لاختيار القطعة مباشرة.',
                            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                          )
                        else
                          ...dispatchedParts.map((p) {
                            final pid = (p['id'] as num).toInt();
                            final disp = (p['dispatched_qty'] as num).toInt();
                            final used = usedMap[pid] ?? 0;
                            final ret = (disp - used).clamp(0, disp);
                            return Container(
                              margin: const EdgeInsets.only(top: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('${p['item_name']}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                                        Text('منصرف: $disp • راجع: $ret', style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: used > 0 ? () => setSheet(() => usedMap[pid] = used - 1) : null,
                                    icon: const Icon(Icons.remove_circle_outline, size: 20),
                                  ),
                                  Text('$used', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: used < disp ? () => setSheet(() => usedMap[pid] = used + 1) : null,
                                    icon: const Icon(Icons.add_circle_outline, size: 20, color: AppColors.primary),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: partsCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات إضافية عن قطع الغيار (اختياري)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: recCtrl,
                    decoration: InputDecoration(
                      labelText: 'توصيات للزيارة القادمة',
                      suffixIcon: VoiceInputButton(controller: recCtrl),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: durCtrl,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'مدة العمل (بالدقائق)'),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: () async {
                      if (summaryCtrl.text.trim().isEmpty) return;
                      final partsSummary = dispatchedParts.isEmpty
                          ? partsCtrl.text.trim()
                          : [
                              ...dispatchedParts.map((p) {
                                final pid = (p['id'] as num).toInt();
                                final used = usedMap[pid] ?? 0;
                                final disp = (p['dispatched_qty'] as num).toInt();
                                return '${p['item_name']}: مستخدم $used من $disp';
                              }),
                              if (partsCtrl.text.trim().isNotEmpty) partsCtrl.text.trim(),
                            ].join(' • ');

                      if (dispatchedParts.isNotEmpty) {
                        final usages = dispatchedParts
                            .map((p) => {
                                  'part_id': (p['id'] as num).toInt(),
                                  'used_qty': usedMap[(p['id'] as num).toInt()] ?? 0,
                                })
                            .toList();
                        try {
                          await widget.api.recordTicketPartsUsage(widget.ticketId, usages: usages);
                        } catch (_) {}
                      }

                      await widget.api.addTaskReport(widget.ticketId, {
                        'summary': summaryCtrl.text.trim(),
                        'parts_used': partsSummary,
                        'recommendations': recCtrl.text.trim(),
                        'duration_minutes': int.tryParse(durCtrl.text) ?? 0,
                        'client_status': 'مكتمل',
                      });
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    },
                    child: const Text('حفظ وإرسال التقرير للمشرف'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (saved == true) _load();
  }

  Future<void> _sendNote() async {
    final text = _noteCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      final note = await widget.api.addTicketNote(widget.ticketId, text, isInternal: _isInternal);
      if (!mounted) return;
      _noteCtrl.clear();
      setState(() => _notes = [..._notes, note]);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _ticket;
    final canManage = widget.currentUser.can('manage_tasks') || widget.currentUser.isManager;

    return Scaffold(
      appBar: AppBar(
        title: Text(t == null ? 'تفاصيل المهمة' : t.ticketNumber),
        actions: [
          if (widget.currentUser.can('view_task_routes') && t != null)
            IconButton(
              tooltip: 'مسار حركة الفنيين',
              onPressed: _openRouteViewer,
              icon: const Icon(Icons.route_rounded),
            ),
          if (canManage && t != null)
            IconButton(
              tooltip: 'تعديل المهمة',
              onPressed: _showEditTicketSheet,
              icon: const Icon(Icons.edit_outlined),
            ),
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading && t == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && t == null
              ? ErrorBanner(message: _error!, onRetry: _load)
              : Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(14),
                        children: [
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      StatusBadge(
                                        label: MasarLabels.priority(t!.priority),
                                        color: MasarLabels.priorityColor(t.priority),
                                        backgroundColor: MasarLabels.priorityBg(t.priority),
                                      ),
                                      StatusBadge(
                                        label: MasarLabels.fieldStatus(t.fieldStatus),
                                        color: MasarLabels.fieldStatusColor(t.fieldStatus),
                                        backgroundColor: MasarLabels.fieldStatusBg(t.fieldStatus),
                                      ),
                                      StatusBadge(
                                        label: MasarLabels.slaState(t.slaState),
                                        color: MasarLabels.slaColor(t.slaState),
                                        backgroundColor: MasarLabels.slaColor(t.slaState).withValues(alpha: 0.12),
                                        icon: Icons.timer_outlined,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(t.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 6),
                                  Text(t.description, style: const TextStyle(fontSize: 14, color: AppColors.textSecondary, height: 1.5)),
                                  const Divider(height: 22),
                                  _InfoRow(label: 'مقدّم الطلب', value: t.requesterName),
                                  if (t.clientAddress.isNotEmpty) _InfoRow(label: 'العنوان', value: t.clientAddress),
                                  _InfoRow(label: 'مشرف المهمة', value: t.supervisorName ?? 'غير محدد'),
                                  _InfoRow(label: 'الفني الأساسي', value: t.assigneeName ?? 'غير مسندة'),
                                  if (t.assistants.isNotEmpty)
                                    _InfoRow(
                                      label: 'فنيون مساعدون',
                                      value: t.assistants.map((a) => a.fullName).join('، '),
                                    ),
                                  if (t.rejectionReason.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: AppColors.dangerSoft,
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          'آخر سبب رفض: ${t.rejectionReason}',
                                          style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600, fontSize: 13),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          SectionHeader(
                            title: 'مهام الفنيين ونقاط التنفيذ (${_subtasks.length})',
                            actionLabel: '+ تخصيص لفني',
                            onAction: _showCreateSubtaskSheet,
                          ),
                          const SizedBox(height: 6),
                          if (_subtasks.isEmpty)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Text(
                                  'لم يتم تخصيص نقاط فرعية للفنيين بعد. اضغط "+ تخصيص لفني" لتقسيم المهمة.',
                                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                                ),
                              ),
                            )
                          else
                            ..._subtasks.map(
                              (st) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            EmployeeAvatar(name: st.assigneeName, hexColor: st.assigneeColor, radius: 16),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(st.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                                                  Text(
                                                    'الفني: ${st.assigneeName} • ${st.doneCount}/${st.totalCount} مكتمل',
                                                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            StatusBadge(
                                              label: st.allDone ? 'مكتمل' : '${st.doneCount}/${st.totalCount}',
                                              color: st.allDone ? AppColors.success : AppColors.primary,
                                              backgroundColor: st.allDone ? AppColors.successSoft : AppColors.primarySoft,
                                            ),
                                          ],
                                        ),
                                        if (st.totalCount > 0) ...[
                                          const SizedBox(height: 8),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(6),
                                            child: LinearProgressIndicator(
                                              value: st.doneCount / st.totalCount,
                                              minHeight: 6,
                                              backgroundColor: AppColors.border,
                                              color: st.allDone ? AppColors.success : AppColors.primary,
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            if (st.items.isNotEmpty)
                                              TextButton.icon(
                                                onPressed: () => _selectAllItems(st, !st.allDone),
                                                icon: Icon(
                                                  st.allDone ? Icons.remove_done_rounded : Icons.done_all_rounded,
                                                  size: 17,
                                                ),
                                                label: Text(st.allDone ? 'إلغاء تحديد الكل' : 'اختيار الكل'),
                                              ),
                                            TextButton.icon(
                                              onPressed: () => _addPointDialog(st),
                                              icon: const Icon(Icons.add_task_rounded, size: 17),
                                              label: const Text('إضافة نقطة'),
                                            ),
                                            const Spacer(),
                                            if (canManage)
                                              IconButton(
                                                tooltip: 'حذف المهمة الفرعية',
                                                onPressed: () async {
                                                  await widget.api.deleteSubtask(widget.ticketId, st.id);
                                                  _load();
                                                },
                                                icon: const Icon(Icons.delete_outline_rounded, size: 19, color: AppColors.danger),
                                              ),
                                          ],
                                        ),
                                        ...st.items.map(
                                          (item) => CheckboxListTile(
                                            dense: true,
                                            contentPadding: EdgeInsets.zero,
                                            value: item.done,
                                            activeColor: AppColors.success,
                                            title: Text(
                                              item.text,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                decoration: item.done ? TextDecoration.lineThrough : null,
                                                color: item.done ? AppColors.textMuted : AppColors.textPrimary,
                                              ),
                                            ),
                                            onChanged: (v) => _toggleCheckItem(st, item, v ?? false),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 12),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('حالة العمل الميداني للمهمة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton.icon(
                                          style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                                          onPressed: () => _setFieldStatus('accepted'),
                                          icon: const Icon(Icons.check_rounded, size: 18),
                                          label: const Text('قبول المهمة'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: _showRejectDialog,
                                          icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.danger),
                                          label: const Text('رفض بسبب', style: TextStyle(color: AppColors.danger)),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      'started_trip',
                                      'arrived',
                                      'work_started',
                                      'paused_later',
                                      'completed',
                                      'departed',
                                      'returning_to_company',
                                      'returned_to_company',
                                    ].map((st) {
                                      final active = t.fieldStatus == st;
                                      return ChoiceChip(
                                        label: Text(MasarLabels.fieldStatus(st)),
                                        selected: active,
                                        onSelected: (_) => _setFieldStatus(st),
                                      );
                                    }).toList(),
                                  ),
                                  if (canManage) ...[
                                    const Divider(height: 22),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        OutlinedButton.icon(
                                          onPressed: _showTransferDialog,
                                          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                                          label: const Text('تحويل لفني آخر'),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: _showAssistantsDialog,
                                          icon: const Icon(Icons.group_add_outlined, size: 18),
                                          label: const Text('إرسال فني مساعد'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          SectionHeader(
                            title: 'تقارير المهمة (${_reports.length})',
                            actionLabel: 'إضافة تقرير',
                            onAction: _showReportSheet,
                          ),
                          if (t.assigneeName != null || t.assistants.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (t.assigneeName != null)
                                  StatusBadge(
                                    label: _reports.any((r) => r.authorId == t.assigneeId || r.authorName == t.assigneeName)
                                        ? '${t.assigneeName!} ✓'
                                        : '${t.assigneeName!} ⏳',
                                    color: _reports.any((r) => r.authorId == t.assigneeId || r.authorName == t.assigneeName)
                                        ? AppColors.success
                                        : AppColors.warning,
                                    backgroundColor: _reports.any((r) => r.authorId == t.assigneeId || r.authorName == t.assigneeName)
                                        ? AppColors.successSoft
                                        : AppColors.warningSoft,
                                  ),
                                ...t.assistants.map((a) {
                                  final done = _reports.any((r) => r.authorId == a.id || r.authorName == a.fullName);
                                  return StatusBadge(
                                    label: done ? '${a.fullName} ✓' : '${a.fullName} ⏳',
                                    color: done ? AppColors.success : AppColors.warning,
                                    backgroundColor: done ? AppColors.successSoft : AppColors.warningSoft,
                                  );
                                }),
                              ],
                            ),
                          ],
                          const SizedBox(height: 6),
                          if (_reports.isEmpty)
                            const Card(
                              child: Padding(
                                padding: EdgeInsets.all(14),
                                child: Text('لم يتم رفع تقرير لهذه المهمة بعد.', style: TextStyle(color: AppColors.textSecondary)),
                              ),
                            )
                          else
                            ..._reports.map(
                              (r) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(r.authorName, style: const TextStyle(fontWeight: FontWeight.w700)),
                                            ),
                                            StatusBadge(
                                              label: r.isInProgress ? 'أثناء العمل' : 'نهائي',
                                              color: r.isInProgress ? AppColors.info : AppColors.success,
                                              backgroundColor: r.isInProgress ? AppColors.infoSoft : AppColors.successSoft,
                                            ),
                                            const SizedBox(width: 6),
                                            StatusBadge(
                                              label: '${r.durationMinutes} د',
                                              color: AppColors.primary,
                                              backgroundColor: AppColors.primarySoft,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(r.summary),
                                        if (r.partsUsed.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(top: 4),
                                            child: Text('القطع المستخدمة: ${r.partsUsed}', style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (_rejections.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            const SectionHeader(title: 'سجل أسباب الرفض (للمشرف والتقييم)'),
                            const SizedBox(height: 6),
                            ..._rejections.map(
                              (rj) => Card(
                                color: AppColors.dangerSoft.withValues(alpha: 0.45),
                                child: ListTile(
                                  leading: const Icon(Icons.report_problem_outlined, color: AppColors.danger),
                                  title: Text(rj.employeeName, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  subtitle: Text(rj.reason),
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          SectionHeader(title: 'الملاحظات (${_notes.length})'),
                          const SizedBox(height: 6),
                          ..._notes.map(
                            (n) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: n.isInternal ? const Color(0xFFFFFBEB) : AppColors.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: n.isInternal ? const Color(0xFFFDE68A) : AppColors.border),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        EmployeeAvatar(name: n.authorName, hexColor: n.authorColor, radius: 13),
                                        const SizedBox(width: 8),
                                        Expanded(child: Text(n.authorName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                                        if (n.isInternal)
                                          const StatusBadge(
                                            label: 'داخلية',
                                            color: AppColors.warning,
                                            backgroundColor: AppColors.warningSoft,
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(n.content),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TaskTimeReportCard(
                            api: widget.api,
                            ticketId: widget.ticketId,
                          ),
                          const SizedBox(height: 10),
                          TaskPartsSection(
                            api: widget.api,
                            ticketId: widget.ticketId,
                            currentUser: widget.currentUser,
                            employees: _employees,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                      decoration: const BoxDecoration(
                        color: AppColors.surface,
                        border: Border(top: BorderSide(color: AppColors.border)),
                      ),
                      child: SafeArea(
                        top: false,
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _noteCtrl,
                                decoration: InputDecoration(
                                  hintText: _isInternal ? 'ملاحظة داخلية للفريق...' : 'تحديث عام...',
                                  suffixIcon: VoiceInputButton(controller: _noteCtrl),
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'تبديل داخلية/عامة',
                              onPressed: () => setState(() => _isInternal = !_isInternal),
                              icon: Icon(
                                _isInternal ? Icons.lock_rounded : Icons.public_rounded,
                                color: _isInternal ? AppColors.warning : AppColors.info,
                              ),
                            ),
                            IconButton.filled(
                              onPressed: _sending ? null : _sendNote,
                              icon: const Icon(Icons.send_rounded),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(width: 112, child: Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 13))),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5))),
        ],
      ),
    );
  }
}
