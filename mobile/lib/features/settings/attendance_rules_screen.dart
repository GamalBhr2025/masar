import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';

class AttendanceRulesScreen extends StatefulWidget {
  final MasarApiClient api;

  const AttendanceRulesScreen({super.key, required this.api});

  @override
  State<AttendanceRulesScreen> createState() => _AttendanceRulesScreenState();
}

class _AttendanceRulesScreenState extends State<AttendanceRulesScreen> {
  final _zoneNameCtrl = TextEditingController(text: 'المقر الرئيسي للشركة');
  final _zoneAddrCtrl = TextEditingController();
  final _latCtrl = TextEditingController();
  final _lngCtrl = TextEditingController();
  final _radiusCtrl = TextEditingController(text: '200');

  final _maxInCtrl = TextEditingController();
  final _maxOutCtrl = TextEditingController();
  final _tzCtrl = TextEditingController(text: '120');
  bool _enforceOutZone = true;

  bool _loading = true;
  bool _savingZone = false;
  bool _savingRules = false;
  bool _locating = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _zoneNameCtrl.dispose();
    _zoneAddrCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _radiusCtrl.dispose();
    _maxInCtrl.dispose();
    _maxOutCtrl.dispose();
    _tzCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppColors.danger : AppColors.success,
      ),
    );
  }

  bool _rulesUnavailable = false;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _rulesUnavailable = false;
    });
    try {
      final zone = await widget.api.getGeofence();
      if (!mounted) return;
      if (zone != null) {
        _zoneNameCtrl.text = zone.name;
        _zoneAddrCtrl.text = zone.address;
        _latCtrl.text = zone.lat.toStringAsFixed(6);
        _lngCtrl.text = zone.lng.toStringAsFixed(6);
        _radiusCtrl.text = '${zone.radiusMeters}';
      }
      try {
        final rules = await widget.api.getAttendanceRules();
        if (!mounted) return;
        _maxInCtrl.text = (rules['latest_check_in_time'] ?? '') as String;
        _maxOutCtrl.text = (rules['latest_check_out_time'] ?? '') as String;
        _enforceOutZone = rules['enforce_checkout_zone'] != false;
        _tzCtrl.text = '${rules['timezone_offset_minutes'] ?? 120}';
      } catch (_) {
        if (mounted) setState(() => _rulesUnavailable = true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickCurrentLocation() async {
    setState(() => _locating = true);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        _toast('يرجى السماح بصلاحية الموقع GPS أولاً', isError: true);
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      if (!mounted) return;
      setState(() {
        _latCtrl.text = pos.latitude.toStringAsFixed(6);
        _lngCtrl.text = pos.longitude.toStringAsFixed(6);
      });
      _toast('تم التقاط موقعك الحالي بنجاح');
    } catch (e) {
      _toast('تعذر التقاط الموقع: $e', isError: true);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _saveZone() async {
    final lat = double.tryParse(_latCtrl.text.trim());
    final lng = double.tryParse(_lngCtrl.text.trim());
    final radius = int.tryParse(_radiusCtrl.text.trim()) ?? 200;
    if (lat == null || lng == null) {
      _toast('أدخل إحداثيات خط العرض وخط الطول أو التقط موقعك الحالي', isError: true);
      return;
    }
    setState(() => _savingZone = true);
    try {
      await widget.api.saveGeofence(
        name: _zoneNameCtrl.text.trim().isEmpty ? 'المقر الرئيسي للشركة' : _zoneNameCtrl.text.trim(),
        address: _zoneAddrCtrl.text.trim(),
        lat: lat,
        lng: lng,
        radiusMeters: radius,
      );
      _toast('تم حفظ النطاق الجغرافي للشركة بنجاح');
    } catch (e) {
      _toast(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _savingZone = false);
    }
  }

  Future<void> _saveRules() async {
    setState(() => _savingRules = true);
    try {
      final res = await widget.api.updateAttendanceRules(
        latestCheckInTime: _maxInCtrl.text.trim(),
        latestCheckOutTime: _maxOutCtrl.text.trim(),
        enforceCheckoutZone: _enforceOutZone,
        timezoneOffsetMinutes: int.tryParse(_tzCtrl.text.trim()) ?? 120,
      );
      _toast((res['message'] ?? 'تم حفظ قواعد الحضور والانصراف') as String);
    } catch (e) {
      _toast(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _savingRules = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إعدادات الحضور والانصراف والنطاق الجغرافي'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!, style: const TextStyle(color: AppColors.danger)))
              : ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.location_on_rounded, color: AppColors.primary),
                                SizedBox(width: 8),
                                Text(
                                  'تحديد النطاق الجغرافي للشركة الجغرافي',
                                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _zoneNameCtrl,
                              decoration: const InputDecoration(labelText: 'اسم المقر / النطاق الجغرافي'),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _zoneAddrCtrl,
                              decoration: const InputDecoration(labelText: 'العنوان (اختياري)'),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _latCtrl,
                                    textDirection: TextDirection.ltr,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                    decoration: const InputDecoration(labelText: 'خط العرض (Lat)'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _lngCtrl,
                                    textDirection: TextDirection.ltr,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                    decoration: const InputDecoration(labelText: 'خط الطول (Lng)'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: _locating ? null : _pickCurrentLocation,
                              icon: const Icon(Icons.my_location_rounded),
                              label: Text(_locating ? 'جاري تحديد موقعك...' : 'التقاط موقعي الحالي (GPS)'),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _radiusCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'نصف القطر المسموح (بالمتر)',
                                helperText: 'مثلاً: 200 متر حول مقر الشركة',
                              ),
                            ),
                            const SizedBox(height: 14),
                            FilledButton.icon(
                              onPressed: _savingZone ? null : _saveZone,
                              icon: const Icon(Icons.save_rounded),
                              label: Text(_savingZone ? 'جاري الحفظ...' : 'حفظ النطاق الجغرافي للشركة'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.schedule_rounded, color: AppColors.warning),
                                SizedBox(width: 8),
                                Text(
                                  'قواعد أوقات الحضور والانصراف',
                                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            if (_rulesUnavailable) ...[
                              Container(
                                padding: const EdgeInsets.all(10),
                                margin: const EdgeInsets.only(bottom: 10),
                                decoration: BoxDecoration(
                                  color: AppColors.warning.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  'قواعد أوقات الحضور والانصراف تتطلب تحديث ملفات الخادم إلى v2.30.0. تعديل النطاق الجغرافي بالأعلى يعمل الآن بشكل طبيعي.',
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.warning),
                                ),
                              ),
                            ],
                            const Text(
                              'أي تسجيل حضور أو انصراف بعد الوقت المحدد يتحوّل تلقائياً إلى طلب معلّق بانتظار موافقة المدير مع ذكر السبب.',
                              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _maxInCtrl,
                              textDirection: TextDirection.ltr,
                              decoration: const InputDecoration(
                                labelText: 'أقصى وقت لتسجيل الحضور (HH:MM)',
                                hintText: '09:30',
                                helperText: 'اتركه فارغاً لإلغاء القيد',
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _maxOutCtrl,
                              textDirection: TextDirection.ltr,
                              decoration: const InputDecoration(
                                labelText: 'أقصى وقت لتسجيل الانصراف (HH:MM)',
                                hintText: '18:00',
                                helperText: 'اتركه فارغاً لإلغاء القيد',
                              ),
                            ),
                            const SizedBox(height: 10),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('تطبيق شرط الزون عند الانصراف أيضاً'),
                              value: _enforceOutZone,
                              onChanged: (v) => setState(() => _enforceOutZone = v),
                            ),
                            TextField(
                              controller: _tzCtrl,
                              textDirection: TextDirection.ltr,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'فرق التوقيت بالدقائق عن UTC',
                                helperText: 'مصر = 120 (UTC+2) • السعودية = 180 (UTC+3)',
                              ),
                            ),
                            const SizedBox(height: 14),
                            FilledButton.icon(
                              onPressed: _savingRules ? null : _saveRules,
                              icon: const Icon(Icons.rule_rounded),
                              label: Text(_savingRules ? 'جاري الحفظ...' : 'حفظ قواعد الحضور والانصراف'),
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
