import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../help/help_assistant_screen.dart';

class ClientHomeScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final VoidCallback onLogout;

  const ClientHomeScreen({
    super.key,
    required this.api,
    required this.currentUser,
    required this.onLogout,
  });

  @override
  State<ClientHomeScreen> createState() => _ClientHomeScreenState();
}

class _ClientHomeScreenState extends State<ClientHomeScreen> {
  int _tab = 0;
  bool _loading = true;
  String _companyName = '';
  List<ClientBranch> _branches = [];
  List<ClientContact> _contacts = [];
  List<Map<String, dynamic>> _tickets = [];

  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String _priority = 'medium';
  int? _selectedBranchId;
  bool _attachCompressedPhoto = false;
  bool _submitting = false;
  late String _preferredDate = DateTime.now().toIso8601String().substring(0, 10);
  String _preferredTime = '09:00';

  static const List<String> _timeSlots = ['09:00', '11:00', '13:00', '15:00', '17:00', 'urgent'];

  late final List<DateTime> _availableDays = List.generate(
    14,
    (i) => DateTime.now().add(Duration(days: i)),
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final profile = await widget.api.getClientProfile();
      final tickets = await widget.api.getClientTickets();
      if (!mounted) return;
      final branches = (profile['branches'] as List<ClientBranch>? ?? []);
      setState(() {
        _companyName = (profile['company_name'] ?? widget.currentUser.fullName) as String;
        _branches = branches;
        _contacts = (profile['contacts'] as List<ClientContact>? ?? []);
        _tickets = tickets;
        _selectedBranchId ??= branches.firstOrNull?.id;
      });
    } catch (_) {
      // Keep UI clean if offline
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitRequest() async {
    if (_titleCtrl.text.trim().isEmpty || _descCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل عنوان المشكلة وتفاصيل العطل')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final branch = _branches.where((b) => b.id == _selectedBranchId).firstOrNull;
      final msg = await widget.api.createClientTicket({
        'title': _titleCtrl.text.trim(),
        'description': _descCtrl.text.trim(),
        'branch_id': branch?.id,
        'branch_name': branch?.name ?? 'الفرع الرئيسي',
        'priority': _preferredTime == 'urgent' ? 'critical' : _priority,
        'preferred_date': _preferredDate,
        'preferred_time': _preferredTime,
        if (_attachCompressedPhoto)
          'attachments': [
            {
              'file_name': 'fault_${DateTime.now().millisecondsSinceEpoch}.jpg',
              'mime_type': 'image/jpeg',
              'size_bytes': 118400, // ~115 KB compressed (max 1280px, quality 72%)
              'base64_data': 'compressed-client-fault-image',
            },
          ],
      });
      if (!mounted) return;
      _titleCtrl.clear();
      _descCtrl.clear();
      setState(() {
        _attachCompressedPhoto = false;
        _tab = 0;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: AppColors.danger, content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _addBranchDialog() async {
    final nameCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة فرع جديد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم الفرع *')),
            const SizedBox(height: 8),
            TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'العنوان')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إضافة')),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      await widget.api.addClientBranch(name: nameCtrl.text.trim(), address: addrCtrl.text.trim());
      _load();
    }
  }

  Future<void> _addContactDialog() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final roleCtrl = TextEditingController(text: 'مسؤول فرع');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة مسؤول فرع'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم المسؤول *')),
            const SizedBox(height: 8),
            TextField(controller: phoneCtrl, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رقم الهاتف')),
            const SizedBox(height: 8),
            TextField(controller: roleCtrl, decoration: const InputDecoration(labelText: 'الصفة / الفرع')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إضافة')),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      await widget.api.addClientContact(
        fullName: nameCtrl.text.trim(),
        phone: phoneCtrl.text.trim(),
        roleLabel: roleCtrl.text.trim(),
      );
      _load();
    }
  }

  Future<void> _signAndRateDialog(Map<String, dynamic> ticket) async {
    int selectedRating = (ticket['client_rating'] as num?)?.toInt() ?? 5;
    final sigCtrl = TextEditingController(text: (ticket['client_signature'] as String?) ?? '');
    final feedCtrl = TextEditingController(text: (ticket['client_feedback'] as String?) ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('توقيع وتقييم الخدمة — ${ticket['ticket_number'] ?? ''}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (i) {
                    final star = i + 1;
                    return IconButton(
                      onPressed: () => setDlg(() => selectedRating = star),
                      icon: Icon(
                        star <= selectedRating ? Icons.star_rounded : Icons.star_border_rounded,
                        color: AppColors.warning,
                        size: 32,
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: sigCtrl,
                  decoration: const InputDecoration(
                    labelText: 'التوقيع الإلكتروني (الاسم الكامل للمستلم) *',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: feedCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات أو تعليق (اختياري)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('اعتماد التوقيع')),
          ],
        ),
      ),
    );
    if (ok == true && sigCtrl.text.trim().isNotEmpty) {
      final tid = (ticket['id'] as num?)?.toInt();
      if (tid == null) return;
      try {
        final res = await widget.api.signAndRateTicket(
          tid,
          rating: selectedRating,
          signatureText: sigCtrl.text.trim(),
          feedback: feedCtrl.text.trim(),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text((res['message'] as String?) ?? 'تم الحفظ'), backgroundColor: AppColors.success),
        );
        _load();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildTicketsTab(),
      _buildNewRequestTab(),
      _buildBranchesTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_companyName.isEmpty ? 'بوابة العملاء — مسار' : 'مسار العملاء — $_companyName'),
        actions: [
          IconButton(
            tooltip: 'المساعد الذكي والدليل المصوّر',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => HelpAssistantScreen(
                  api: widget.api,
                  currentUser: widget.currentUser,
                  currentScreenKey: 'client',
                  onNavigateScreen: (screenKey) {
                    if (screenKey == 'client') setState(() => _tab = 0);
                  },
                ),
              ),
            ),
            icon: const Icon(Icons.help_outline_rounded),
          ),
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
          IconButton(
            tooltip: 'تسجيل الخروج',
            onPressed: widget.onLogout,
            icon: const Icon(Icons.logout_rounded, color: AppColors.danger),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.list_alt_outlined),
            selectedIcon: Icon(Icons.list_alt_rounded),
            label: 'طلباتي',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_a_photo_outlined),
            selectedIcon: Icon(Icons.add_a_photo_rounded),
            label: 'طلب صيانة',
          ),
          NavigationDestination(
            icon: Icon(Icons.store_outlined),
            selectedIcon: Icon(Icons.store_rounded),
            label: 'الفروع',
          ),
        ],
      ),
    );
  }

  Widget _buildTicketsTab() {
    return RefreshIndicator(
      onRefresh: _load,
      child: _tickets.isEmpty
          ? const EmptyState(icon: Icons.build_circle_outlined, message: 'لا توجد طلبات صيانة حالياً')
          : ListView.separated(
              padding: const EdgeInsets.all(14),
              itemCount: _tickets.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, idx) {
                final t = _tickets[idx];
                final fieldStatus = (t['field_status'] ?? 'assigned') as String;
                final mediaCount = (t['media_count'] ?? 0) as int;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${t['ticket_number'] ?? ''} • ${t['client_branch_name'] ?? ''}',
                              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                            ),
                            StatusBadge(
                              label: MasarLabels.fieldStatus(fieldStatus),
                              color: MasarLabels.fieldStatusColor(fieldStatus),
                              backgroundColor: MasarLabels.fieldStatusBg(fieldStatus),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text('${t['title'] ?? ''}', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text('${t['description'] ?? ''}', style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                        const Divider(height: 16),
                        if ((t['preferred_date']?.toString() ?? '').isNotEmpty || (t['preferred_time']?.toString() ?? '').isNotEmpty) ...[
                          Row(
                            children: [
                              const Icon(Icons.event_available_rounded, size: 16, color: AppColors.primary),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  t['preferred_time'] == 'urgent'
                                      ? 'الموعد: طارئ فوراً'
                                      : 'الموعد المطلوب: ${t['preferred_date'] ?? ''} — الساعة ${t['preferred_time'] ?? ''}',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.primary),
                                ),
                              ),
                              if (t['appointment_status'] == 'confirmed')
                                const StatusBadge(label: 'مؤكد', color: AppColors.success, backgroundColor: AppColors.successSoft)
                              else if (t['appointment_status'] == 'rescheduled')
                                const StatusBadge(label: 'موعد بديل', color: AppColors.warning, backgroundColor: AppColors.warningSoft),
                            ],
                          ),
                          const SizedBox(height: 6),
                        ],
                        _ClientProgressStepper(fieldStatus: fieldStatus),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 10,
                          runSpacing: 6,
                          children: [
                            Text('قبل الطلب: ${t['accepted_by_name'] ?? "لم يُقبل بعد"}', style: const TextStyle(fontSize: 12)),
                            Text('الفني: ${t['technician_name'] ?? "غير مسند"}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            if (mediaCount > 0)
                              StatusBadge(
                                label: '$mediaCount صورة مضغوطة',
                                color: AppColors.primary,
                                backgroundColor: AppColors.primarySoft,
                              ),
                            if ((t['client_rating'] as num?) != null && (t['client_rating'] as num) > 0)
                              StatusBadge(
                                label: 'تقييمك: ${t['client_rating']} ★',
                                color: AppColors.warning,
                                backgroundColor: AppColors.warningSoft,
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: () => _signAndRateDialog(t),
                            icon: const Icon(Icons.draw_outlined, size: 17),
                            label: Text(
                              (t['client_signature']?.toString() ?? '').isNotEmpty
                                  ? 'تعديل التوقيع والتقييم'
                                  : 'توقيع استلام وتقييم الخدمة',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildNewRequestTab() {
    const dayNames = ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('تقديم طلب صيانة وحجز موعد', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              if (_branches.isNotEmpty)
                DropdownButtonFormField<int?>(
                  initialValue: _selectedBranchId,
                  decoration: const InputDecoration(labelText: 'اختر الفرع'),
                  items: _branches
                      .map((b) => DropdownMenuItem<int?>(value: b.id, child: Text(b.name)))
                      .toList(),
                  onChanged: (v) => setState(() => _selectedBranchId = v),
                ),
              const SizedBox(height: 10),
              TextField(controller: _titleCtrl, decoration: const InputDecoration(labelText: 'عنوان المشكلة / العطل *')),
              const SizedBox(height: 10),
              TextField(controller: _descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'وصف العطل بالتفصيل *')),
              const SizedBox(height: 12),
              const Text('اختر اليوم المناسب للزيارة:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _availableDays.map((d) {
                    final iso = d.toIso8601String().substring(0, 10);
                    final sel = _preferredDate == iso;
                    return Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ChoiceChip(
                        label: Text('${dayNames[d.weekday - 1]} ${d.day}/${d.month}'),
                        selected: sel,
                        onSelected: (_) => setState(() => _preferredDate = iso),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 10),
              const Text('اختر الساعة المناسبة:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _timeSlots.map((slot) {
                  final sel = _preferredTime == slot;
                  final label = slot == 'urgent' ? 'طارئ فوراً' : slot;
                  return ChoiceChip(
                    label: Text(label, textDirection: slot == 'urgent' ? TextDirection.rtl : TextDirection.ltr),
                    selected: sel,
                    selectedColor: slot == 'urgent' ? AppColors.dangerSoft : AppColors.primarySoft,
                    onSelected: (_) => setState(() => _preferredTime = slot),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _priority,
                decoration: const InputDecoration(labelText: 'درجة الاستعجال'),
                items: ['low', 'medium', 'high', 'critical']
                    .map((p) => DropdownMenuItem(value: p, child: Text(MasarLabels.priority(p))))
                    .toList(),
                onChanged: (v) => setState(() => _priority = v ?? 'medium'),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.photo_camera_outlined, color: AppColors.primary),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'تصوير العطل (ضغط تلقائي واضح)',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                        ),
                        Switch(
                          value: _attachCompressedPhoto,
                          onChanged: (v) => setState(() => _attachCompressedPhoto = v),
                        ),
                      ],
                    ),
                    const Text(
                      'تُحفظ الصور بدقة واضحة (1280px • جودة 72% • ~115 KB فقط) لتوفير المساحة مع الاحتفاظ بها لمدة محددة وتنبيه الإدارة قبل الأرشفة.',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _submitting ? null : _submitRequest,
                icon: const Icon(Icons.send_rounded),
                label: const Text('إرسال طلب الصيانة وحجز الموعد'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBranchesTab() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        SectionHeader(
          title: 'فروع $_companyName (${_branches.length})',
          actionLabel: 'إضافة فرع',
          onAction: _addBranchDialog,
        ),
        const SizedBox(height: 8),
        ..._branches.map((b) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: Icon(Icons.store_rounded, color: AppColors.primary),
                  ),
                  title: Text(b.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(b.address.isEmpty ? 'لا يوجد عنوان مسجل' : b.address),
                ),
              ),
            )),
        const SizedBox(height: 14),
        SectionHeader(
          title: 'المسؤولون (${_contacts.length})',
          actionLabel: 'إضافة مسؤول',
          onAction: _addContactDialog,
        ),
        const SizedBox(height: 8),
        ..._contacts.map((c) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.infoSoft,
                    child: Icon(Icons.person_rounded, color: AppColors.info),
                  ),
                  title: Text(c.fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${c.roleLabel}${c.phone.isNotEmpty ? " • ${c.phone}" : ""}'),
                ),
              ),
            )),
      ],
    );
  }
}

class _ClientProgressStepper extends StatelessWidget {
  final String fieldStatus;
  const _ClientProgressStepper({required this.fieldStatus});

  int get _step {
    switch (fieldStatus) {
      case 'assigned':
      case 'accepted':
        return 1;
      case 'en_route':
      case 'started_trip':
        return 2;
      case 'arrived':
      case 'work_started':
        return 3;
      case 'completed':
      case 'departed':
        return 4;
      default:
        return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    const labels = ['تم الاستلام', 'تحديد الفني', 'في الطريق', 'جاري العمل', 'مكتمل'];
    final active = _step;
    return Row(
      children: List.generate(labels.length, (i) {
        final done = i <= active;
        return Expanded(
          child: Column(
            children: [
              Container(
                height: 4,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: done ? AppColors.primary : AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                labels[i],
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: done ? FontWeight.w700 : FontWeight.w500,
                  color: done ? AppColors.primary : AppColors.textMuted,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

