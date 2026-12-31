import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/rafiq_mascot.dart';
import '../auth/password_reset_requests_screen.dart';
import '../auth/registration_requests_screen.dart';
import '../departments/internal_requests_screen.dart';
import '../employees/employees_screen.dart';
import '../inventory/inventory_screen.dart';
import '../settings/attendance_rules_screen.dart';
import '../settings/owner_control_screen.dart';
import '../sticker/sticker_screen.dart';
import 'help_assistant_screen.dart';
import 'voice_task_wizard_sheet.dart';

class _CommandOption {
  final String id;
  final String label;
  final IconData icon;
  final int score;
  final VoidCallback execute;

  const _CommandOption({
    required this.id,
    required this.label,
    required this.icon,
    required this.score,
    required this.execute,
  });
}

/// "رفيق مسار" — Smart Arabic (Egyptian & MSA) voice command assistant.
/// v2.31.0: NEVER auto-executes on pause/finalResult. Supports continuous
/// multi-sentence dictation (append mode), quick clear button, and only
/// executes once the user reviews the text and explicitly confirms.
class VoiceCommandSheet extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final String currentScreenKey;
  final ValueChanged<String> onNavigateTab;

  const VoiceCommandSheet({
    super.key,
    required this.api,
    required this.currentUser,
    required this.currentScreenKey,
    required this.onNavigateTab,
  });

  static Future<void> open(
    BuildContext context, {
    required MasarApiClient api,
    required Employee currentUser,
    required String currentScreenKey,
    required ValueChanged<String> onNavigateTab,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => VoiceCommandSheet(
        api: api,
        currentUser: currentUser,
        currentScreenKey: currentScreenKey,
        onNavigateTab: onNavigateTab,
      ),
    );
  }

  @override
  State<VoiceCommandSheet> createState() => _VoiceCommandSheetState();
}

class _VoiceCommandSheetState extends State<VoiceCommandSheet> {
  final _speech = SpeechToText();
  final _ctrl = TextEditingController();
  bool _listening = false;
  String _baseText = '';
  String _voiceStatus = '';
  String _feedback = '';
  List<_CommandOption> _suggestions = const [];

  @override
  void dispose() {
    _speech.stop();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _toggleMic() async {
    if (_listening) {
      await _speech.stop();
      setState(() {
        _listening = false;
        _voiceStatus = _ctrl.text.trim().isNotEmpty
            ? 'تم الإيقاف. يمكنك إكمال الكلام أو الضغط على «تأكيد وتنفيذ الأمر الآن».'
            : 'تم إيقاف الاستماع.';
      });
      return;
    }

    final ok = await _speech.initialize(
      onError: (e) {
        if (!mounted) return;
        setState(() {
          _listening = false;
          _voiceStatus = 'تعذر تشغيل الميكروفون: ${e.errorMsg}';
        });
      },
      onStatus: (s) {
        if (!mounted) return;
        if (s == 'done' || s == 'notListening') {
          setState(() {
            _listening = false;
            if (_ctrl.text.trim().isNotEmpty) {
              _voiceStatus = 'توقف الاستماع مؤقتاً — اضغط الميكروفون لإكمال كلامك أو اضغط «تأكيد وتنفيذ الأمر الآن».';
            }
          });
        }
      },
    );

    if (!ok) {
      if (!mounted) return;
      setState(() => _voiceStatus = 'الميكروفون غير متاح — تحقق من إذن الصوت أو اكتب أمرك.');
      return;
    }

    // Preserve previous dictated text so user can dictate multiple sentences
    _baseText = _ctrl.text.trim();

    setState(() {
      _listening = true;
      _feedback = '';
      _suggestions = const [];
      _voiceStatus = _baseText.isEmpty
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
          _ctrl.text = combined;
          _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
          if (res.finalResult) {
            _listening = false;
            _voiceStatus = 'تم التقاط كلامك — راجعه ثم اضغط «تأكيد وتنفيذ الأمر الآن» (أو اضغط الميكروفون للإضافة).';
          }
        });
      },
    );
  }

  void _clearAll() {
    if (_listening) _speech.stop();
    setState(() {
      _listening = false;
      _baseText = '';
      _ctrl.clear();
      _voiceStatus = '';
      _feedback = '';
      _suggestions = const [];
    });
  }

  String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'[\u064B-\u0652]'), '')
      .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  Set<String> _tokens(String normText) {
    final out = <String>{};
    for (final raw in normText.split(' ')) {
      if (raw.isEmpty) continue;
      out.add(raw);
      if (raw.startsWith('ال') && raw.length > 3) {
        out.add(raw.substring(2));
      } else if (raw.startsWith('وال') && raw.length > 4) {
        out.add(raw.substring(3));
      } else if (raw.startsWith('لل') && raw.length > 3) {
        out.add(raw.substring(2));
      } else if (raw.startsWith('بال') && raw.length > 4) {
        out.add(raw.substring(3));
      }
    }
    return out;
  }

  int _score(String normQuery, Set<String> tokens, {List<String> phrases = const [], List<String> words = const []}) {
    var total = 0;
    for (final p in phrases) {
      final np = _norm(p);
      if (np.isNotEmpty && (' $normQuery ').contains(' $np ')) {
        total += 6;
      }
    }
    for (final w in words) {
      final nw = _norm(w);
      if (nw.isNotEmpty && tokens.contains(nw)) {
        total += 3;
      }
    }
    return total;
  }

  void _toast(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppColors.danger : AppColors.success,
      ),
    );
  }

  void _execute(String raw) {
    if (_listening) {
      _speech.stop();
      setState(() => _listening = false);
    }

    final q = _norm(raw);
    if (q.isEmpty) {
      setState(() {
        _feedback = 'اضغط الميكروفون وتحدّث أو اكتب أمرك (مثال: «افتح مهمة جديدة للعميل شركة النور»).';
        _suggestions = const [];
      });
      return;
    }

    final toks = _tokens(q);
    final u = widget.currentUser;
    final nav = Navigator.of(context);
    final candidates = <_CommandOption>[];

    void addIf(String id, String label, IconData icon, int score, VoidCallback run) {
      if (score > 0) {
        candidates.add(_CommandOption(id: id, label: label, icon: icon, score: score, execute: run));
      }
    }

    // 0) Create NEW task by voice
    var createTaskScore = _score(
      q,
      toks,
      phrases: ['مهمه جديده', 'افتح مهمه', 'اعمل مهمه', 'انشاء مهمه', 'باسم العميل', 'مهمه للعميل'],
    );
    if (toks.contains('مهمه') && (toks.contains('عميل') || toks.contains('عنوان') || toks.contains('عنوانه'))) {
      createTaskScore += 8;
    }
    addIf(
      'create_task',
      'إنشاء مهمة جديدة بالصوت (العميل والفنيين وقطع الغيار)',
      Icons.add_task_rounded,
      createTaskScore,
      () {
        nav.pop();
        VoiceTaskWizardSheet.open(
          context,
          api: widget.api,
          currentUser: u,
          initialTranscript: raw,
        );
      },
    );

    // 1) Registration requests
    addIf(
      'registrations',
      'طلبات تسجيل الحسابات الجديدة',
      Icons.person_add_alt_1_outlined,
      _score(
        q,
        toks,
        phrases: ['طلبات تسجيل', 'تسجيل حساب', 'تفعيل حساب', 'قبول مستخدم', 'طلبات التفعيل', 'حساب جديد'],
        words: ['تفعيل', 'تسجيل'],
      ),
      () {
        if (!u.isOwner && u.permissions['approve_registrations'] != true) {
          setState(() => _feedback = 'عذراً، تفعيل الحسابات الجديدة متاح للمالك فقط أو من يملك صلاحيته.');
          return;
        }
        nav.pop();
        nav.push(MaterialPageRoute(builder: (_) => RegistrationRequestsScreen(api: widget.api)));
      },
    );

    // 2) Internal requests routing
    var reqScore = _score(
      q,
      toks,
      phrases: ['طلب داخلي', 'الطلبات الداخليه', 'اعمل طلب', 'اوجه طلب', 'توجيه طلب', 'تحويل طلب'],
      words: ['طلبات', 'اوجه', 'وجه'],
    );
    if (toks.contains('طلب') && (toks.contains('محاسب') || toks.contains('مشتريات') || toks.contains('صيانه') || toks.contains('قسم'))) {
      reqScore += 5;
    }
    addIf(
      'internal_requests',
      'الطلبات الداخلية (توجيه لقسم)',
      Icons.swap_horiz_rounded,
      reqScore,
      () {
        nav.pop();
        nav.push(MaterialPageRoute(builder: (_) => InternalRequestsScreen(api: widget.api, currentUser: u)));
        _toast('تم فتح شاشة الطلبات الداخلية');
      },
    );

    // 3) Password reset requests
    addIf(
      'password_reset',
      'طلبات استعادة كلمة المرور',
      Icons.lock_reset_rounded,
      _score(
        q,
        toks,
        phrases: ['نسيت كلمه المرور', 'استعاده كلمه المرور', 'طلبات كلمه المرور', 'اعاده تعيين'],
        words: ['باسورد', 'مرور', 'استعاده'],
      ),
      () {
        if (u.role != 'admin' && !u.isOwner) {
          setState(() => _feedback = 'هذا القسم متاح لمدير النظام أو المالك فقط.');
          return;
        }
        nav.pop();
        nav.push(MaterialPageRoute(builder: (_) => PasswordResetRequestsScreen(api: widget.api)));
      },
    );

    // 4) Inventory & spare parts
    addIf(
      'inventory',
      'المخزون وقطع الغيار',
      Icons.inventory_2_outlined,
      _score(
        q,
        toks,
        phrases: ['قطع الغيار', 'قطع غيار', 'نقص مخزون'],
        words: ['مخزون', 'مخزن', 'مستودع', 'اصناف', 'صنف'],
      ),
      () {
        nav.pop();
        nav.push(MaterialPageRoute(builder: (_) => InventoryScreen(api: widget.api, currentUser: u)));
        _toast('تم فتح شاشة المخزون وقطع الغيار');
      },
    );

    // 5) Geofence & Attendance Rules
    addIf(
      'attendance_rules',
      'إعدادات الحضور والنطاق الجغرافي',
      Icons.edit_location_alt_rounded,
      _score(
        q,
        toks,
        phrases: ['النطاق الجغرافي', 'نطاق الشركه', 'نطاق الحضور', 'اعدادات الحضور', 'اعدادات الزون', 'اقصي وقت'],
        words: ['نطاق', 'جغرافي', 'زون'],
      ),
      () {
        if (!u.isOwner && !u.can('manage_geofence')) {
          setState(() => _feedback = 'ليس لديك صلاحية تعديل إعدادات النطاق الجغرافي وأوقات الحضور.');
          return;
        }
        nav.pop();
        nav.push(MaterialPageRoute(builder: (_) => AttendanceRulesScreen(api: widget.api)));
      },
    );

    // 6) Owner panel / backup / credentials
    addIf(
      'owner_control',
      u.isOwner ? 'لوحة المالك والبيانات' : 'تغيير بيانات الدخول',
      Icons.admin_panel_settings_outlined,
      _score(
        q,
        toks,
        phrases: ['لوحه المالك', 'اداره المالك', 'تفريغ البيانات', 'نسخه احتياطيه', 'تغيير البريد', 'تغيير كلمه المرور'],
        words: ['مالك', 'تفريغ', 'احتياطيه', 'احتياطي'],
      ),
      () {
        nav.pop();
        nav.push(MaterialPageRoute(builder: (_) => OwnerControlScreen(api: widget.api, currentUser: u)));
      },
    );

    // 7) Label / Sticker designer
    addIf(
      'sticker',
      'مصمم ملصق التعريف',
      Icons.qr_code_2_rounded,
      _score(
        q,
        toks,
        phrases: ['ملصق التعريف', 'ملصق الصيانه', 'طباعه ملصق'],
        words: ['ملصق', 'استيكر', 'باركود'],
      ),
      () {
        nav.pop();
        nav.push(MaterialPageRoute(builder: (_) => const StickerAndReceiptScreen()));
      },
    );

    // 8) Employees directory
    addIf(
      'employees',
      'دليل الموظفين',
      Icons.people_outline_rounded,
      _score(
        q,
        toks,
        phrases: ['دليل الموظفين', 'فريق العمل'],
        words: ['موظفين', 'فنيين', 'موظف', 'فريق'],
      ),
      () {
        nav.pop();
        nav.push(MaterialPageRoute(builder: (_) => EmployeesScreen(api: widget.api, currentUser: u)));
      },
    );

    // 9) Attendance & Accountant tab
    addIf(
      'attendance',
      'الحضور الجغرافي والمحاسب',
      Icons.access_time_rounded,
      _score(
        q,
        toks,
        phrases: ['الحضور والانصراف', 'تسجيل حضور', 'تسجيل انصراف'],
        words: ['محاسب', 'حضور', 'انصراف', 'غياب', 'جدول', 'اجازات', 'اجازه'],
      ),
      () {
        nav.pop();
        widget.onNavigateTab('attendance');
        _toast('تم فتح شاشة الحضور الجغرافي والانصراف');
      },
    );

    // 10) Map tab
    addIf(
      'map',
      'خريطة تحركات الفنيين',
      Icons.map_outlined,
      _score(
        q,
        toks,
        phrases: ['موقع الفني', 'تحركات الفنيين', 'فين الفني'],
        words: ['خريطه', 'تحركات', 'gps'],
      ),
      () {
        nav.pop();
        widget.onNavigateTab('map');
      },
    );

    // 11) Tasks tab
    addIf(
      'tasks',
      'المهام الميدانية',
      Icons.assignment_outlined,
      _score(
        q,
        toks,
        phrases: ['المهام الميدانيه', 'بلاغ صيانه'],
        words: ['مهام', 'مهمه', 'بلاغ', 'بلاغات'],
      ),
      () {
        nav.pop();
        widget.onNavigateTab('tasks');
      },
    );

    candidates.sort((a, b) => b.score.compareTo(a.score));

    if (candidates.isEmpty) {
      nav.pop();
      nav.push(MaterialPageRoute(
        builder: (_) => HelpAssistantScreen(
          api: widget.api,
          currentUser: u,
          currentScreenKey: widget.currentScreenKey,
          onNavigateScreen: widget.onNavigateTab,
        ),
      ));
      return;
    }

    if (candidates.length == 1 || candidates[0].score >= candidates[1].score + 3) {
      candidates[0].execute();
      return;
    }

    setState(() {
      _feedback = 'وجدت أكثر من خيار قريب لطلبك — اختر الشاشة المقصودة:';
      _suggestions = candidates.take(3).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final quickCommands = [
      'افتح مهمة جديدة',
      'توجيه طلب للمحاسب',
      'افتح الحضور',
      'طلبات تسجيل الحسابات',
      'النطاق الجغرافي',
      'افتح المخزون',
      'افتح الخريطة',
      if (widget.currentUser.isOwner) 'لوحة المالك',
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                RafiqMascot(size: 52, animate: _listening),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('رفيق مسار', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      Text(
                        'تحدّث كما تريد حتى تنتهي تماماً، ولن أنفّذ أي أمر إلا بعد تأكيدك.',
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Center(
              child: GestureDetector(
                onTap: _toggleMic,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: _listening ? 82 : 70,
                  height: _listening ? 82 : 70,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _listening ? AppColors.danger : AppColors.primary,
                    boxShadow: [
                      BoxShadow(
                        color: (_listening ? AppColors.danger : AppColors.primary).withValues(alpha: 0.35),
                        blurRadius: _listening ? 22 : 10,
                        spreadRadius: _listening ? 4 : 1,
                      ),
                    ],
                  ),
                  child: Icon(
                    _listening ? Icons.stop_rounded : Icons.mic_rounded,
                    color: Colors.white,
                    size: 36,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _voiceStatus.isNotEmpty
                  ? _voiceStatus
                  : (_listening ? 'جاري الاستماع...' : 'اضغط الميكروفون للتحدث (يمكنك التوقف والإكمال بحرية)'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _listening ? AppColors.danger : AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              maxLines: 3,
              minLines: 1,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                hintText: 'سيظهر كلامك هنا لتراجعه قبل التنفيذ...',
                prefixIcon: const Icon(Icons.edit_note_rounded, color: AppColors.primary),
                suffixIcon: IconButton(
                  tooltip: 'مسح النص',
                  icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                  onPressed: _clearAll,
                ),
              ),
            ),
            if (_feedback.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                _feedback,
                style: TextStyle(
                  color: _suggestions.isEmpty ? AppColors.danger : AppColors.primaryDark,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            if (_suggestions.isNotEmpty) ...[
              const SizedBox(height: 8),
              ..._suggestions.map((opt) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: FilledButton.tonalIcon(
                      onPressed: opt.execute,
                      icon: Icon(opt.icon, size: 18),
                      label: Text(opt.label),
                    ),
                  )),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => _execute(_ctrl.text),
              icon: const Icon(Icons.check_circle_outline_rounded),
              label: const Text('تأكيد وتنفيذ الأمر الآن'),
            ),
            const SizedBox(height: 12),
            const Text('أوامر سريعة:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: quickCommands
                  .map((cmd) => ActionChip(
                        avatar: const Icon(Icons.bolt_rounded, size: 16),
                        label: Text(cmd, style: const TextStyle(fontSize: 12.5)),
                        onPressed: () => _execute(cmd),
                      ))
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}
