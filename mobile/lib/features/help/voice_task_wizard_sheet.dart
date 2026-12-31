import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/rafiq_mascot.dart';

/// Smart Voice-to-Task Wizard launched by "رفيق مسار".
/// Parses spoken Arabic phrases (client name, address, technicians, spare parts,
/// and notes), lets the manager review/edit every field (by voice or tap),
/// creates the ticket, and automatically dispatches the selected spare parts.
class VoiceTaskWizardSheet extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final String initialTranscript;

  const VoiceTaskWizardSheet({
    super.key,
    required this.api,
    required this.currentUser,
    this.initialTranscript = '',
  });

  static Future<Ticket?> open(
    BuildContext context, {
    required MasarApiClient api,
    required Employee currentUser,
    String initialTranscript = '',
  }) {
    return showModalBottomSheet<Ticket?>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => VoiceTaskWizardSheet(
        api: api,
        currentUser: currentUser,
        initialTranscript: initialTranscript,
      ),
    );
  }

  @override
  State<VoiceTaskWizardSheet> createState() => _VoiceTaskWizardSheetState();
}

class _VoiceTaskWizardSheetState extends State<VoiceTaskWizardSheet> {
  final _speech = SpeechToText();
  final _rawCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _clientCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _minutesCtrl = TextEditingController(text: '60');

  List<Employee> _allTechs = [];
  List<Map<String, dynamic>> _allParts = [];
  final Set<int> _selectedTechIds = {};
  final Map<int, int> _selectedPartQty = {};

  bool _loading = true;
  bool _saving = false;
  bool _listening = false;
  String _statusText = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _rawCtrl.text = widget.initialTranscript;
    _loadData();
  }

  @override
  void dispose() {
    _speech.stop();
    _rawCtrl.dispose();
    _titleCtrl.dispose();
    _clientCtrl.dispose();
    _addressCtrl.dispose();
    _descCtrl.dispose();
    _minutesCtrl.dispose();
    super.dispose();
  }

  String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'[\u064B-\u0652]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  Future<void> _loadData() async {
    try {
      final emps = await widget.api.getEmployees();
      final inv = await widget.api.getInventory();
      final items = ((inv['items'] as List?) ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _allTechs = emps.where((e) => e.role != 'client').toList();
        _allParts = items;
        _loading = false;
      });
      if (widget.initialTranscript.trim().isNotEmpty) {
        _parseTranscript(widget.initialTranscript);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  void _parseTranscript(String text) {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return;
    final normFull = _norm(cleaned);

    // 1) Extract client name if mentioned
    final clientMatch = RegExp(
      r'(?:باسم\s+العميل|للعميل|العميل)\s+([^\n،,]+?)(?=\s+(?:عنوان|في\s+عنوان|الفني|الفنين|مع\s+الفني|قطع|القطع|بخصوص|المطلوب|التفاصيل|وصف)|$)',
    ).firstMatch(cleaned);
    if (clientMatch != null) {
      final c = clientMatch.group(1)!.trim();
      if (c.isNotEmpty) {
        _clientCtrl.text = c;
        if (_titleCtrl.text.trim().isEmpty) {
          _titleCtrl.text = 'مهمة صيانة — $c';
        }
      }
    }

    // 2) Extract address if mentioned
    final addrMatch = RegExp(
      r'(?:عنوانه|عنوانها|العنوان|عنوان)\s+([^\n،,]+?)(?=\s+(?:الفني|الفنين|مع\s+الفني|قطع|القطع|بخصوص|المطلوب|التفاصيل|وصف)|$)',
    ).firstMatch(cleaned);
    if (addrMatch != null) {
      _addressCtrl.text = addrMatch.group(1)!.trim();
    }

    // 3) Extract description / notes if mentioned
    final descMatch = RegExp(
      r'(?:بخصوص|المطلوب|التفاصيل|ملاحظات|وصف)\s+(.+)$',
    ).firstMatch(cleaned);
    if (descMatch != null) {
      _descCtrl.text = descMatch.group(1)!.trim();
    } else if (_descCtrl.text.trim().isEmpty) {
      _descCtrl.text = cleaned;
    }

    // 4) Fallback title
    if (_titleCtrl.text.trim().isEmpty) {
      _titleCtrl.text = _clientCtrl.text.trim().isNotEmpty
          ? 'مهمة — ${_clientCtrl.text.trim()}'
          : 'مهمة جديدة (رفيق مسار)';
    }

    // 5) Match real technicians by first name or full name
    for (final t in _allTechs) {
      final fn = _norm(t.fullName);
      final first = fn.split(' ').first;
      if (normFull.contains(fn) || (first.length >= 3 && (' $normFull ').contains(' $first '))) {
        _selectedTechIds.add(t.id);
      }
    }

    // 6) Match real spare parts from inventory
    for (final item in _allParts) {
      final id = (item['id'] as num?)?.toInt();
      final name = _norm('${item['name'] ?? ''}');
      if (id == null || name.isEmpty) continue;
      final qty = (item['quantity'] as num?)?.toInt() ?? 0;
      if (qty <= 0) continue;
      final words = name.split(' ').where((w) => w.length >= 3).toList();
      final matched = normFull.contains(name) ||
          (words.isNotEmpty && words.every((w) => normFull.contains(w)));
      if (matched) {
        _selectedPartQty[id] = _selectedPartQty[id] ?? 1;
      }
    }

    setState(() {
      _statusText = 'تم استخراج البيانات — راجعها واضغط «إنشاء المهمة».';
    });
  }

  String _baseText = '';

  Future<void> _toggleMic() async {
    if (_listening) {
      await _speech.stop();
      setState(() {
        _listening = false;
        _statusText = 'تم إيقاف التسجيل — اضغط ✨ لتحليل النص أو الميكروفون لإكمال كلامك.';
      });
      return;
    }

    final ok = await _speech.initialize(
      onError: (e) {
        if (!mounted) return;
        setState(() {
          _listening = false;
          _statusText = 'تعذر تشغيل الميكروفون: ${e.errorMsg}';
        });
      },
      onStatus: (s) {
        if (!mounted) return;
        if (s == 'done' || s == 'notListening') {
          setState(() {
            _listening = false;
            if (_rawCtrl.text.trim().isNotEmpty) {
              _statusText = 'توقف الاستماع مؤقتاً — اضغط الميكروفون للإضافة أو ✨ لتحليل النص.';
            }
          });
        }
      },
    );
    if (!ok) {
      if (!mounted) return;
      setState(() => _statusText = 'الميكروفون غير متاح — تحقق من إذن الصوت أو اكتب التفاصيل.');
      return;
    }

    _baseText = _rawCtrl.text.trim();
    setState(() {
      _listening = true;
      _statusText = _baseText.isEmpty
          ? 'جاري الاستماع بالعربية... تحدّث الآن'
          : 'جاري الاستماع للإضافة على كلامك السابق...';
    });
    await _speech.listen(
      listenOptions: SpeechListenOptions(partialResults: true, localeId: 'ar_EG'),
      onResult: (res) {
        if (!mounted) return;
        final words = res.recognizedWords.trim();
        final combined = _baseText.isEmpty
            ? words
            : (words.isEmpty ? _baseText : '$_baseText $words');
        setState(() {
          _rawCtrl.text = combined;
          _rawCtrl.selection = TextSelection.collapsed(offset: _rawCtrl.text.length);
          if (res.finalResult) {
            _listening = false;
            _statusText = 'تم التقاط كلامك — اضغط الميكروفون للإكمال أو ✨ لتحليل النص.';
          }
        });
      },
    );
  }

  Future<void> _submit() async {
    final client = _clientCtrl.text.trim();
    final title = _titleCtrl.text.trim().isEmpty
        ? (client.isNotEmpty ? 'مهمة — $client' : 'مهمة جديدة')
        : _titleCtrl.text.trim();
    final desc = _descCtrl.text.trim().isEmpty ? title : _descCtrl.text.trim();
    if (client.isEmpty) {
      setState(() => _error = 'يرجى إدخال اسم العميل أولاً');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final techIds = _selectedTechIds.toList();
      final ticket = await widget.api.createTicket({
        'title': title,
        'description': desc,
        'requester_name': client,
        'client_address': _addressCtrl.text.trim(),
        'priority': 'medium',
        'expected_minutes': int.tryParse(_minutesCtrl.text.trim()) ?? 60,
        if (techIds.isNotEmpty) 'assignee_id': techIds.first,
        if (techIds.isNotEmpty) 'leader_id': techIds.first,
        if (techIds.length > 1) 'assistant_ids': techIds.sublist(1),
      });

      var dispatchedCount = 0;
      for (final entry in _selectedPartQty.entries) {
        if (entry.value <= 0) continue;
        try {
          await widget.api.dispatchTicketPart(
            ticket.id,
            inventoryItemId: entry.key,
            dispatchedQty: entry.value,
            assignedTo: techIds.isNotEmpty ? techIds.first : null,
            note: 'صرف تلقائي عبر رفيق مسار',
          );
          dispatchedCount++;
        } catch (_) {}
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            dispatchedCount > 0
                ? 'تم إنشاء المهمة ${ticket.ticketNumber} وصرف $dispatchedCount صنف من قطع الغيار بنجاح'
                : 'تم إنشاء المهمة ${ticket.ticketNumber} بنجاح',
          ),
          backgroundColor: AppColors.success,
        ),
      );
      Navigator.pop(context, ticket);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(context).viewInsets.bottom + 18),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                RafiqMascot(size: 46, animate: _listening),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('إنشاء مهمة جديدة مع رفيق مسار', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      Text('تحدّث بصوتك وسأملأ البيانات والفنيين وقطع الغيار', style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                    ],
                  ),
                ),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: _listening ? AppColors.danger : AppColors.primary,
                  ),
                  onPressed: _toggleMic,
                  icon: Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded),
                ),
              ],
            ),
            if (_statusText.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(_statusText, style: TextStyle(fontSize: 12, color: _listening ? AppColors.danger : AppColors.primaryDark, fontWeight: FontWeight.w700)),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _rawCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'الأمر الصوتي (مثال: العميل النور عنوانه مدينة نصر الفني خالد قطع كابل)',
                suffixIcon: IconButton(
                  tooltip: 'تحليل النص',
                  onPressed: () => _parseTranscript(_rawCtrl.text),
                  icon: const Icon(Icons.auto_awesome_rounded, color: AppColors.primary),
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (_loading)
              const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
            else ...[
              TextField(
                controller: _clientCtrl,
                decoration: const InputDecoration(labelText: 'اسم العميل *', prefixIcon: Icon(Icons.business_outlined)),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _addressCtrl,
                decoration: const InputDecoration(labelText: 'العنوان', prefixIcon: Icon(Icons.location_on_outlined)),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: 'عنوان المهمة', prefixIcon: Icon(Icons.title_rounded)),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'التفاصيل المطلوب تنفيذها', prefixIcon: Icon(Icons.description_outlined)),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _minutesCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'الوقت المتوقع (دقيقة)', prefixIcon: Icon(Icons.timer_outlined)),
              ),
              const SizedBox(height: 12),
              const Text('الفني / الفنيون المكلّفون:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              const SizedBox(height: 6),
              if (_allTechs.isEmpty)
                const Text('لا يوجد فنيون مضافون حالياً', style: TextStyle(fontSize: 12, color: AppColors.textSecondary))
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _allTechs.map((t) {
                    final sel = _selectedTechIds.contains(t.id);
                    return FilterChip(
                      selected: sel,
                      label: Text(t.fullName, style: const TextStyle(fontSize: 12)),
                      onSelected: (v) => setState(() {
                        if (v) {
                          _selectedTechIds.add(t.id);
                        } else {
                          _selectedTechIds.remove(t.id);
                        }
                      }),
                    );
                  }).toList(),
                ),
              const SizedBox(height: 12),
              const Text('قطع الغيار المطلوب تجهيزها:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              const SizedBox(height: 6),
              if (_allParts.isEmpty)
                const Text('لا توجد أصناف في المخزون حالياً', style: TextStyle(fontSize: 12, color: AppColors.textSecondary))
              else
                ..._allParts.take(12).map((item) {
                  final id = (item['id'] as num?)?.toInt() ?? 0;
                  final avail = (item['quantity'] as num?)?.toInt() ?? 0;
                  final qty = _selectedPartQty[id] ?? 0;
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${item['name'] ?? ''}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    subtitle: Text('المتوفر: $avail', style: const TextStyle(fontSize: 11.5)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline, size: 20),
                          onPressed: qty > 0 ? () => setState(() => _selectedPartQty[id] = qty - 1) : null,
                        ),
                        Text('$qty', style: const TextStyle(fontWeight: FontWeight.w800)),
                        IconButton(
                          icon: const Icon(Icons.add_circle_outline, size: 20),
                          onPressed: qty < avail ? () => setState(() => _selectedPartQty[id] = qty + 1) : null,
                        ),
                      ],
                    ),
                  );
                }),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12.5)),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _saving ? null : _submit,
                icon: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check_circle_outline_rounded),
                label: Text(_saving ? 'جاري إنشاء المهمة...' : 'إنشاء المهمة وتجهيز القطع'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
