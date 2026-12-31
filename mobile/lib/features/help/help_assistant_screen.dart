import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/voice_input_button.dart';

class _GuideCallout {
  final int num;
  final String title;
  final String desc;
  const _GuideCallout(this.num, this.title, this.desc);
}

class _GuideTopic {
  final String id;
  final String title;
  final String screenKey;
  final List<String> roles;
  final IconData icon;
  final String summary;
  final List<String> keywords;
  final List<String> steps;
  final List<_GuideCallout> callouts;

  const _GuideTopic({
    required this.id,
    required this.title,
    required this.screenKey,
    required this.roles,
    required this.icon,
    required this.summary,
    required this.keywords,
    required this.steps,
    required this.callouts,
  });

  bool canAccess(Employee user) {
    if (roles.contains('all')) return true;
    if (user.role == 'admin') return true;
    return roles.contains(user.role);
  }
}

const List<_GuideTopic> _localGuideTopics = [
  _GuideTopic(
    id: 'login',
    title: 'تسجيل الدخول وطلب حساب جديد',
    screenKey: 'login',
    roles: ['all'],
    icon: Icons.login_rounded,
    summary: 'بوابة الدخول الموحّدة وطلب إنشاء حساب موظف أو عميل جديد بموافقة الإدارة.',
    keywords: ['دخول', 'تسجيل', 'باسورد', 'كلمه المرور', 'حساب جديد', 'لينك الخادم', 'سيرفر', 'login'],
    steps: [
      'أدخل بريدك الإلكتروني وكلمة المرور واضغط «تسجيل الدخول».',
      'لو مستخدم جديد اضغط «طلب إنشاء حساب جديد» وانتظر موافقة الإدارة.',
      'لتغيير رابط الخادم استخدم خيار إعداد الخادم أسفل الشاشة.',
    ],
    callouts: [
      _GuideCallout(1, 'حقول الدخول', 'تتعرف تلقائياً على دورك وتفتح الشاشة المناسبة لك.'),
      _GuideCallout(2, 'طلب حساب جديد', 'يصل للإدارة للموافقة وتحديد الصلاحيات والقسم.'),
      _GuideCallout(3, 'رابط الخادم', 'لربط التطبيق بسيرفر الشركة الخاص.'),
    ],
  ),
  _GuideTopic(
    id: 'dashboard',
    title: 'الشاشة الرئيسية ولوحة القيادة',
    screenKey: 'dashboard',
    roles: ['admin', 'supervisor'],
    icon: Icons.dashboard_rounded,
    summary: 'متابعة مؤشرات الحضور والمهام والالتزام SLA وتنبيهات القرب والمخزون.',
    keywords: ['رئيسيه', 'لوحه', 'ملخص', 'احصائيات', 'kpi', 'مؤشرات', 'اشعارات', 'هوم', 'dashboard'],
    steps: [
      'راجع بطاقات المؤشرات السريعة (حضور اليوم، المهام النشطة، SLA، نقص المخزون).',
      'اضغط على جرس الإشعارات أعلى الشاشة لمتابعة الطلبات والتنبيهات الفورية.',
      'يمكن للمدير إخفاء أو إظهار أي بطاقة من «إعدادات واجهة البرنامج».',
    ],
    callouts: [
      _GuideCallout(1, 'جرس الإشعارات', 'يعرض كل التنبيهات غير المقروءة.'),
      _GuideCallout(2, 'تنبيه القرب', 'يخبر المدير عند وجود موظف قريب من مهمة.'),
      _GuideCallout(3, 'بطاقات المؤشرات', 'ملخص فوري للحضور والمهام والمخزون.'),
    ],
  ),
  _GuideTopic(
    id: 'tickets',
    title: 'المهام والمهام المنتهية والفلاتر',
    screenKey: 'tickets',
    roles: ['admin', 'supervisor', 'agent'],
    icon: Icons.assignment_rounded,
    summary: 'إنشاء مهام فردية أو جماعية، متابعة الحالة، وفلترة أرشيف المهام المنتهية.',
    keywords: ['مهمه', 'مهام', 'تذكره', 'مهمه جديده', 'منتهيه', 'ارشيف', 'فلتر', 'اسناد', 'فنيين', 'جماعيه', 'task', 'شغل'],
    steps: [
      'افتح تبويب «المهام» واستخدم الفلاتر (الكل / جارية / المنتهية).',
      'لإضافة مهمة جديدة (مدير/مشرف) اضغط «+ مهمة جديدة» وحدد فني واحد أو أكثر.',
      'في المهام المنتهية يمكنك الفلترة باسم الفني أو الفترة الزمنية.',
    ],
    callouts: [
      _GuideCallout(1, 'تبويبات الحالة', 'فصل المهام الحالية عن أرشيف المنتهية.'),
      _GuideCallout(2, 'فلتر الأشخاص والتاريخ', 'بحث سريع حسب الفني أو الفترة.'),
      _GuideCallout(3, 'زر مهمة جديدة', 'إسناد لأكثر من فني مع وقت متوقع.'),
    ],
  ),
  _GuideTopic(
    id: 'ticket_detail',
    title: 'تفاصيل المهمة والزيارات والتقارير',
    screenKey: 'tickets',
    roles: ['admin', 'supervisor', 'agent'],
    icon: Icons.edit_note_rounded,
    summary: 'تسجيل تحرك GPS، المهام الفرعية، استكمال المهمة على أكثر من زيارة، التقرير الفني، والرفض/التحويل.',
    keywords: ['تفاصيل', 'زياره', 'زيارات', 'استكمال', 'تاجيل', 'تقرير', 'تحويل', 'مساعد', 'رفض', 'سبب الرفض', 'مهام فرعيه'],
    steps: [
      'اضغط على المهمة لتحديث الحالة (تحرك → وصل → بدأ العمل → إنهاء أو استكمال لاحقاً).',
      'علّم النقاط الفرعية المنجزة أو اضغط «تحديد الكل».',
      'اكتب تقريراً فنياً أثناء العمل أو عند الانتهاء لكسب نقاط التقييم.',
    ],
    callouts: [
      _GuideCallout(1, 'حركة GPS', 'يوثق البداية والوصول والمغادرة فقط.'),
      _GuideCallout(2, 'المهام الفرعية', 'تخصيص نقاط عمل لكل فني.'),
      _GuideCallout(3, 'سجل الزيارات', 'متابعة المهام متعددة الزيارات.'),
    ],
  ),
  _GuideTopic(
    id: 'map',
    title: 'خريطة التتبع الحية GPS',
    screenKey: 'map',
    roles: ['admin', 'supervisor'],
    icon: Icons.map_rounded,
    summary: 'متابعة الفنيين على خريطة OpenStreetMap الحية ومناطق الحضور والمهام القريبة.',
    keywords: ['خريطه', 'تتبع', 'موقع', 'مكان الفني', 'قريب', 'مهام قريبه', 'gps', 'map', 'فين الفني'],
    steps: [
      'افتح تبويب «الخريطة» لرؤية مواقع الفنيين الحية ونطاق الشركة (Geofence).',
      'راقب تنبيهات القرب الجغرافي لإسناد المهام القريبة لأقرب فني.',
      'اضغط زر التحديث لإعادة فحص المسافات وإرسال التنبيهات.',
    ],
    callouts: [
      _GuideCallout(1, 'الخريطة الحية', 'مواقع الفنيين والمهام والنطاق الجغرافي.'),
      _GuideCallout(2, 'تنبيه القرب', 'تذكير فوري بالمهام القريبة.'),
    ],
  ),
  _GuideTopic(
    id: 'attendance',
    title: 'الحضور والانصراف داخل وخارج نطاق الشركة',
    screenKey: 'attendance',
    roles: ['all'],
    icon: Icons.my_location_rounded,
    summary: 'تسجيل الحضور والانصراف بالنطاق الجغرافي الجغرافي، وطلب حضور من خارج الشركة مع السبب.',
    keywords: ['حضور', 'انصراف', 'بصمه', 'زون', 'خارج الشركه', 'بره الشركه', 'تاخير', 'تأخر', 'غياب', 'محاسب', 'excel', 'csv'],
    steps: [
      'افتح شاشة «الحضور» أو «حضوري» من الشريط السفلي.',
      'داخل نطاق الشركة: اضغط «تسجيل حضور» أو «تسجيل انصراف» مباشرةً.',
      'خارج نطاق الشركة: أرسل طلب حضور مع كتابة السبب لمراجعة المدير والمحاسب.',
    ],
    callouts: [
      _GuideCallout(1, 'الحضور داخل نطاق الشركة', 'يتحقق من الموقع تلقائياً via GPS.'),
      _GuideCallout(2, 'طلب خارج نطاق الشركة', 'يُرسل إشعار للمدير والمحاسب مع السبب.'),
      _GuideCallout(3, 'سجل الجميع', 'يظهر للمحاسب والمدير مع تصدير Excel.'),
    ],
  ),
  _GuideTopic(
    id: 'schedule',
    title: 'جدول الحضور والإجازات وتبديل الأيام',
    screenKey: 'schedule',
    roles: ['all'],
    icon: Icons.calendar_month_rounded,
    summary: 'تنسيق الجدول الأسبوعي/الشهري مسبقاً، وطلب الإجازة أو التأخر أو تبديل يوم مع زميل.',
    keywords: ['جدول', 'اجازه', 'اجازات', 'راحه', 'تبديل', 'بدل يوم', 'طلب اجازه', 'شهر', 'اسبوع', 'شيفت', 'schedule', 'swap'],
    steps: [
      'ادخل شاشة «الحضور» ثم اختر تبويب «الجدول الشهري».',
      'الموظف: حدد يوماً أو عدة أيام لطلب إجازة أو تأخر أو تبديل مع زميل.',
      'في التبديل: يوافق الزميل أولاً ثم المدير للاعتماد النهائي وتحديث الجدول تلقائياً.',
    ],
    callouts: [
      _GuideCallout(1, 'تعبئة الشهر / طلب', 'المدير ينسق والموظف يرسل الطلب.'),
      _GuideCallout(2, 'الشبكة الملونة', 'أخضر عمل، رمادي راحة، أصفر إجازة.'),
      _GuideCallout(3, 'سلسلة الموافقة', 'زميل أولاً ثم المدير للتبديل.'),
    ],
  ),
  _GuideTopic(
    id: 'requests',
    title: 'الطلبات الداخلية والأقسام وطلب الشراء',
    screenKey: 'requests',
    roles: ['all'],
    icon: Icons.swap_horiz_rounded,
    summary: 'تقديم طلبات داخلية (مثل قطعة غيار) وتحويلها بين الأقسام ومتابعة التنفيذ.',
    keywords: ['طلب داخلي', 'طلبات داخليه', 'قطعه غيار', 'طلب شراء', 'شراء', 'تحويل طلب', 'قسم', 'اقسام', 'مشتريات', 'صيانه'],
    steps: [
      'افتح تبويب «الطلبات» (بجانب المهام).',
      'اضغط «طلب جديد» واختر القسم المحوّل إليه والتفاصيل.',
      'عند الرفض بسبب نقص قطعة هاردوير يقترح التطبيق تلقائياً إنشاء طلب شراء.',
    ],
    callouts: [
      _GuideCallout(1, 'صلاحية الرؤية', 'الموظف يرى سجله فقط والمدير يرى الكل.'),
      _GuideCallout(2, 'طلب شراء تلقائي', 'مقترح عند الرفض لنقص قطعة.'),
    ],
  ),
  _GuideTopic(
    id: 'inventory',
    title: 'المخزون وقطع الغيار',
    screenKey: 'inventory',
    roles: ['all'],
    icon: Icons.inventory_2_rounded,
    summary: 'متابعة أرصدة قطع الغيار وتنبيهات النقص وصرف أو توريد الكميات.',
    keywords: ['مخزون', 'مخزن', 'قطع غيار', 'صنف', 'كميه', 'نقص مخزون', 'صرف قطعه', 'توريد', 'sku', 'inventory'],
    steps: [
      'افتح «المزيد» ← «المخزون وقطع الغيار».',
      'استخدم فلتر «نقص مخزون» لمعرفة الأصناف التي وصلت للحد الأدنى.',
      'استخدم زري (− / +) لصرف أو توريد قطعة.',
    ],
    callouts: [
      _GuideCallout(1, 'فلتر النقص', 'يعرض القطع التي تحتاج إعادة توريد.'),
      _GuideCallout(2, 'صرف/توريد سريع', 'تنبيه تلقائي للمديرين عند الانخفاض.'),
    ],
  ),
  _GuideTopic(
    id: 'evaluations',
    title: 'النقاط والتقييم والجزاءات المتكررة',
    screenKey: 'evaluations',
    roles: ['admin', 'supervisor'],
    icon: Icons.analytics_rounded,
    summary: 'ترتيب شهري وسنوي للنقاط من المهام والسرعة والحضور وتقييم العميل، وخصم الجزاءات التصاعدية.',
    keywords: ['نقاط', 'تقييم', 'مكافاه', 'ترتيب', 'جزاء', 'خصم', 'عقاب', 'مخالفه', 'تكرار', 'افضل فني'],
    steps: [
      'افتح «المزيد» ← «تقييم أداء الفنيين وأسباب الرفض».',
      'بدّل بين الترتيب الشهري والسنوي لمراجعة النقاط وتقييم العملاء.',
      'الجزاء المتكرر بنفس السبب يربط تلقائياً ويقترح خصماً تصاعدياً (−5 ← −10 ← −15).',
    ],
    callouts: [
      _GuideCallout(1, 'معادلة النقاط', 'تشمل تقييم العميل بالنجوم.'),
      _GuideCallout(2, 'الجزاء المتكرر', 'خصم تصاعدي مرتبط تلقائياً.'),
    ],
  ),
  _GuideTopic(
    id: 'permissions',
    title: 'دليل الموظفين وإدارة الصلاحيات',
    screenKey: 'permissions',
    roles: ['admin'],
    icon: Icons.admin_panel_settings_rounded,
    summary: 'إدارة الموظفين وتعيين صلاحيات كل موظف بمفاتيح سهلة ووراثة إعدادات القسم.',
    keywords: ['صلاحيات', 'صلاحيه', 'موظف', 'موظفين', 'دليل الموظفين', 'تحكم', 'اضافه موظف', 'permissions'],
    steps: [
      'افتح «المزيد» ← «إدارة صلاحيات الموظفين».',
      'اختر الموظف وعدّل مفاتيح الصلاحيات المطلوبة.',
      'عند ربط الموظف بقسم مثل «المحاسبة»، يرث إعدادات القسم تلقائياً.',
    ],
    callouts: [
      _GuideCallout(1, 'وراثة القسم', 'إعداد موحد لكل أعضاء القسم.'),
      _GuideCallout(2, 'مفاتيح التفعيل', 'تحكم سريع لكل صلاحية.'),
    ],
  ),
  _GuideTopic(
    id: 'client_portal',
    title: 'بوابة العملاء والتوقيع والتقييم',
    screenKey: 'client',
    roles: ['client', 'admin'],
    icon: Icons.store_rounded,
    summary: 'حجز موعد صيانة، رفع صور أعطال مضغوطة، متابعة الطلب، والتوقيع والتقييم بالنجوم.',
    keywords: ['عميل', 'عملاء', 'بوابه العملاء', 'حجز موعد', 'موعد صيانه', 'طارئ', 'صوره العطل', 'فروع', 'توقيع', 'نجوم'],
    steps: [
      'من تبويب «طلب صيانة» اختر الفرع واليوم والساعة (أو طارئ) وارفق صورة العطل.',
      'من تبويب «طلباتي» تابع حالة الطلب خطوة بخطوة.',
      'بعد إتمام الخدمة اضغط «توقيع استلام وتقييم الخدمة» واختر النجوم واكتب اسمك.',
    ],
    callouts: [
      _GuideCallout(1, 'حجز الموعد', 'اختيار يوم وساعة أو طلب طارئ.'),
      _GuideCallout(2, 'التوقيع والنجوم', 'يُضاف لتقرير PDF ولنقاط الفني.'),
    ],
  ),
  _GuideTopic(
    id: 'settings',
    title: 'الإعدادات والترخيص والنسخ الاحتياطي',
    screenKey: 'license',
    roles: ['admin'],
    icon: Icons.vpn_key_rounded,
    summary: 'حالة الاشتراك وتفعيل الرخصة، طلبات التسجيل، إعدادات الواجهة، والنسخ الاحتياطي.',
    keywords: ['اعدادات', 'ترخيص', 'رخصه', 'تفعيل', 'اشتراك', 'كود تفعيل', 'طلبات تسجيل', 'واجهه', 'نسخه احتياطيه', 'backup', 'license'],
    steps: [
      'افتح «المزيد» لتصل للترخيص وطلبات التسجيل وإدارة الصور وإعدادات الواجهة.',
      'لتجديد الاشتراك الصق كود التفعيل الصادر من «مفتاح المالك».',
    ],
    callouts: [
      _GuideCallout(1, 'الترخيص', 'عرض معرّف الخادم والأيام المتبقية.'),
      _GuideCallout(2, 'الأرشفة والواجهة', 'ضبط مدة الصور وإظهار الشاشات.'),
    ],
  ),
];

String _normAr(String input) {
  return input
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll(RegExp(r'[ىي]'), 'ي')
      .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

class HelpAssistantScreen extends StatefulWidget {
  final MasarApiClient api;
  final Employee currentUser;
  final String currentScreenKey;
  final ValueChanged<String>? onNavigateScreen;

  const HelpAssistantScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.currentScreenKey = 'dashboard',
    this.onNavigateScreen,
  });

  @override
  State<HelpAssistantScreen> createState() => _HelpAssistantScreenState();
}

class _HelpAssistantScreenState extends State<HelpAssistantScreen> {
  final _queryCtrl = TextEditingController();
  int _tab = 0; // 0 = AI Assistant, 1 = Illustrated Guide
  _GuideTopic? _activeTopic;
  String? _aiAnswer;
  bool _canAccessActive = true;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _activeTopic = _localGuideTopics.firstWhere(
      (t) => t.screenKey == widget.currentScreenKey || t.id == widget.currentScreenKey,
      orElse: () => widget.currentUser.role == 'client'
          ? _localGuideTopics.firstWhere((t) => t.id == 'client_portal')
          : _localGuideTopics.first,
    );
    _canAccessActive = _activeTopic!.canAccess(widget.currentUser);
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  List<String> get _suggestions {
    final role = widget.currentUser.role;
    if (role == 'client') {
      return [
        'إزاي أحجز موعد صيانة؟',
        'فين أوقّع وأقيّم الخدمة بالنجوم؟',
        'إزاي أرفع صورة العطل؟',
      ];
    }
    if (role == 'admin' || role == 'supervisor') {
      return [
        'إزاي أعمل مهمة جديدة لأكثر من فني؟',
        'فين جدول الإجازات والتبديل؟',
        'إزاي أصدر خصم نقاط لمخالفة متكررة؟',
        'فين أفعّل أو أجدد الرخصة؟',
        'إزاي أتابع نقص قطع الغيار؟',
      ];
    }
    return [
      'إزاي أسجل حضور من بره الشركة؟',
      'فين أطلب إجازة أو تبديل يوم؟',
      'إزاي أسجل استكمال المهمة في يوم تاني؟',
      'فين أعمل طلب قطعة غيار؟',
    ];
  }

  _GuideTopic _matchLocal(String question) {
    final qNorm = _normAr(question);
    final tokens = qNorm.split(' ').where((w) => w.length >= 2).toList();
    final cur = _normAr(widget.currentScreenKey);

    _GuideTopic best = _localGuideTopics.first;
    int bestScore = -1;

    for (final topic in _localGuideTopics) {
      int score = 0;
      if (cur.isNotEmpty && (_normAr(topic.screenKey) == cur || _normAr(topic.id) == cur)) {
        score += qNorm.isEmpty ? 10 : 2;
      }
      final titleNorm = _normAr(topic.title);
      final sumNorm = _normAr(topic.summary);
      for (final kw in topic.keywords.map(_normAr)) {
        if (qNorm.contains(kw)) {
          score += 8;
        } else {
          for (final tk in tokens) {
            if (kw.contains(tk) || tk.contains(kw)) score += 3;
          }
        }
      }
      for (final tk in tokens) {
        if (titleNorm.contains(tk)) score += 4;
        if (sumNorm.contains(tk)) score += 2;
      }
      if (score > bestScore) {
        bestScore = score;
        best = topic;
      }
    }
    return best;
  }

  Future<void> _ask(String question) async {
    final q = question.trim();
    if (q.isEmpty) return;
    _queryCtrl.text = q;
    setState(() => _asking = true);

    // Local smart engine runs immediately and works 100% offline.
    final localMatch = _matchLocal(q);
    bool canAccess = localMatch.canAccess(widget.currentUser);
    String answer = canAccess
        ? 'وجدت لك الشرح الأنسب في شاشة «${localMatch.title}». ${localMatch.summary}'
        : 'استفسارك يخص «${localMatch.title}»، وهذه الميزة متاحة للمديرين أو أصحاب الصلاحية فقط. تواصل مع الإدارة لتفعيلها.';

    // Optionally enrich from server when online (non-blocking fallback to local).
    try {
      final res = await widget.api.askHelp(q, currentScreen: widget.currentScreenKey);
      if (res['answer'] is String && (res['answer'] as String).isNotEmpty) {
        answer = res['answer'] as String;
      }
      if (res['can_access'] is bool) {
        canAccess = res['can_access'] as bool;
      }
      final targetId = (res['topic'] as Map?)?['id']?.toString();
      if (targetId != null) {
        final found = _localGuideTopics.where((t) => t.id == targetId).firstOrNull;
        if (found != null) {
          setState(() {
            _activeTopic = found;
            _canAccessActive = canAccess;
            _aiAnswer = answer;
            _asking = false;
          });
          return;
        }
      }
    } catch (_) {
      // Keep local offline result silently.
    }

    if (!mounted) return;
    setState(() {
      _activeTopic = localMatch;
      _canAccessActive = canAccess;
      _aiAnswer = answer;
      _asking = false;
    });
  }

  void _navigateTo(_GuideTopic topic) {
    final nav = widget.onNavigateScreen;
    if (nav != null) {
      Navigator.of(context).pop();
      nav(topic.screenKey);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('افتح شاشة «${topic.title}» من القائمة الرئيسية أو المزيد')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentLabel = _localGuideTopics
        .firstWhere(
          (t) => t.screenKey == widget.currentScreenKey || t.id == widget.currentScreenKey,
          orElse: () => _localGuideTopics.first,
        )
        .title;

    return Scaffold(
      appBar: AppBar(
        title: const Text('المساعد الذكي والدليل المصوّر'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: () => setState(() => _tab = 0),
                  icon: Icon(
                    Icons.auto_awesome_rounded,
                    color: _tab == 0 ? AppColors.primary : AppColors.textMuted,
                    size: 18,
                  ),
                  label: Text(
                    'البحث والمساعد AI',
                    style: TextStyle(
                      fontWeight: _tab == 0 ? FontWeight.w800 : FontWeight.w500,
                      color: _tab == 0 ? AppColors.primary : AppColors.textMuted,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  onPressed: () => setState(() => _tab = 1),
                  icon: Icon(
                    Icons.menu_book_rounded,
                    color: _tab == 1 ? AppColors.primary : AppColors.textMuted,
                    size: 18,
                  ),
                  label: Text(
                    'الدليل المصوّر (${_localGuideTopics.length})',
                    style: TextStyle(
                      fontWeight: _tab == 1 ? FontWeight.w800 : FontWeight.w500,
                      color: _tab == 1 ? AppColors.primary : AppColors.textMuted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      body: _tab == 0 ? _buildAiTab(currentLabel) : _buildCatalogTab(),
    );
  }

  Widget _buildAiTab(String currentLabel) {
    final topic = _activeTopic!;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          color: AppColors.primarySoft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.place_outlined, color: AppColors.primaryDark, size: 19),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'موقعك الحالي: $currentLabel',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.primaryDark),
                  ),
                ),
                const StatusBadge(label: 'يعمل أوفلاين', color: AppColors.success, backgroundColor: AppColors.successSoft),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _queryCtrl,
                onSubmitted: _ask,
                decoration: InputDecoration(
                  hintText: 'اكتب سؤالك بالعربي أو بالعامية (مثال: فين جدول الإجازات؟)',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: VoiceInputButton(controller: _queryCtrl, onSubmitted: _ask),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _asking ? null : () => _ask(_queryCtrl.text),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16)),
              child: _asking
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('اسأل'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _suggestions
              .map(
                (s) => ActionChip(
                  avatar: const Icon(Icons.lightbulb_outline_rounded, size: 15, color: AppColors.primary),
                  label: Text(s, style: const TextStyle(fontSize: 11.5)),
                  onPressed: () => _ask(s),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 14),
        if (_aiAnswer != null)
          Card(
            color: _canAccessActive ? Colors.white : AppColors.warningSoft,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    _canAccessActive ? Icons.auto_awesome_rounded : Icons.lock_outline_rounded,
                    color: _canAccessActive ? AppColors.primary : AppColors.warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(_aiAnswer!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 10),
        _buildTopicVisualCard(topic, _canAccessActive),
      ],
    );
  }

  Widget _buildCatalogTab() {
    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: _localGuideTopics.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final t = _localGuideTopics[i];
        final canAccess = t.canAccess(widget.currentUser);
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: (canAccess ? AppColors.primary : AppColors.textMuted).withValues(alpha: 0.14),
              child: Icon(t.icon, color: canAccess ? AppColors.primary : AppColors.textMuted),
            ),
            title: Text(t.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            subtitle: Text(t.summary, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
            trailing: canAccess
                ? const Icon(Icons.chevron_left_rounded)
                : const Icon(Icons.lock_outline_rounded, size: 18, color: AppColors.warning),
            onTap: () => setState(() {
              _activeTopic = t;
              _canAccessActive = canAccess;
              _aiAnswer = 'شرح شاشة «${t.title}» بالأرقام التوضيحية:';
              _tab = 0;
            }),
          ),
        );
      },
    );
  }

  Widget _buildTopicVisualCard(_GuideTopic topic, bool canAccess) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.primarySoft,
                  child: Icon(topic.icon, color: AppColors.primaryDark),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(topic.title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                      Text(topic.summary, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Mini annotated screen preview with numbered red callout badges
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Row(
                      children: [
                        Icon(topic.icon, color: Colors.white, size: 16),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            topic.title,
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const Text('معاينة الشاشة', style: TextStyle(color: Colors.white70, fontSize: 10)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...topic.callouts.map(
                    (c) => Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: const Color(0xFFE11D48).withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(color: Color(0xFFE11D48), shape: BoxShape.circle),
                            child: Text(
                              '${c.num}',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c.title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                                Text(c.desc, style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text('خطوات الاستخدام السريعة:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            const SizedBox(height: 6),
            ...topic.steps.asMap().entries.map(
                  (e) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${e.key + 1}. ', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary)),
                        Expanded(child: Text(e.value, style: const TextStyle(fontSize: 12.5))),
                      ],
                    ),
                  ),
                ),
            const SizedBox(height: 10),
            if (canAccess && widget.onNavigateScreen != null)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _navigateTo(topic),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: Text('انتقل الآن إلى «${topic.title}»'),
                ),
              )
            else if (!canAccess)
              const StatusBadge(
                label: 'هذه الشاشة تتطلب صلاحية مدير / مشرف',
                color: AppColors.warning,
                backgroundColor: AppColors.warningSoft,
              ),
          ],
        ),
      ),
    );
  }
}
