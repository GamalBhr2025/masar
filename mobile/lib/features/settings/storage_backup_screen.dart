import 'package:material_ui/material_ui.dart';
import '../../core/models/models.dart';
import '../../core/services/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';

class StorageBackupScreen extends StatefulWidget {
  final MasarApiClient api;

  const StorageBackupScreen({super.key, required this.api});

  @override
  State<StorageBackupScreen> createState() => _StorageBackupScreenState();
}

class _StorageBackupScreenState extends State<StorageBackupScreen> {
  bool _loading = true;
  MediaStats _stats = const MediaStats();
  Map<String, dynamic> _archive = {};
  int _retentionDays = 60;
  int _warnDays = 7;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final stats = await widget.api.getMediaStats();
      final manifest = await widget.api.getBackupManifest();
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _retentionDays = stats.retentionDays;
        _warnDays = stats.warnDays;
        _archive = (manifest['archive'] as Map<String, dynamic>?) ?? {};
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveSettings() async {
    final msg = await widget.api.saveMediaSettings(retentionDays: _retentionDays, warnDays: _warnDays);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    _load();
  }

  Future<void> _sendReminder() async {
    final msg = await widget.api.notifyExpiringMedia();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _cleanup() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تنظيف الصور المنتهية'),
        content: const Text(
          'سيتم حذف الصور والملفات التي انتهت مدة حفظها فقط، مع بقاء جميع المهام والتقارير وأسماء المسؤولين محفوظة بشكل دائم.\nهل تأكدت من أخذ نسخة احتياطية؟',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تأكيد التنظيف'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final msg = await widget.api.cleanupExpiredMedia();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      _load();
    }
  }

  String _fmtBytes(int bytes) {
    if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    return '${(bytes / 1024).round()} KB';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة الصور والنسخ الاحتياطي'),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
                if (_stats.expiringSoonCount > 0 || _stats.expiredCount > 0)
                  Card(
                    color: AppColors.warningSoft,
                    child: ListTile(
                      leading: const Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 30),
                      title: const Text('تنبيه قبل حذف الذاكرة', style: TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text(
                        'يوجد ${_stats.expiringSoonCount} ملف يقترب من الانتهاء (${_fmtBytes(_stats.expiringSoonBytes)}) و${_stats.expiredCount} ملف منتهٍ.\nيُنصح بعمل نسخة احتياطية مؤرشفة الآن.',
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: KpiCard(
                        title: 'الصور الحالية',
                        value: '${_stats.totalFiles}',
                        subtitle: _fmtBytes(_stats.totalBytes),
                        icon: Icons.photo_library_outlined,
                        color: AppColors.primary,
                        bgColor: AppColors.primarySoft,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: KpiCard(
                        title: 'قريبة الانتهاء',
                        value: '${_stats.expiringSoonCount}',
                        subtitle: 'تنبيه قبل ${_stats.warnDays} أيام',
                        icon: Icons.schedule_rounded,
                        color: AppColors.warning,
                        bgColor: AppColors.warningSoft,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('سياسة ضغط وحفظ الصور', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        const SizedBox(height: 4),
                        const Text(
                          'تُضغط الصور تلقائياً بدقة واضحة وحجم قليل (حد أقصى 500 KB للصورة) لحماية الذاكرة.',
                          style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                initialValue: [30, 60, 90].contains(_retentionDays) ? _retentionDays : 60,
                                decoration: const InputDecoration(labelText: 'مدة الحفظ (يوم)'),
                                items: const [
                                  DropdownMenuItem(value: 30, child: Text('30 يوماً')),
                                  DropdownMenuItem(value: 60, child: Text('60 يوماً')),
                                  DropdownMenuItem(value: 90, child: Text('90 يوماً')),
                                ],
                                onChanged: (v) => setState(() => _retentionDays = v ?? 60),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                initialValue: [3, 7, 14].contains(_warnDays) ? _warnDays : 7,
                                decoration: const InputDecoration(labelText: 'التنبيه قبل (يوم)'),
                                items: const [
                                  DropdownMenuItem(value: 3, child: Text('3 أيام')),
                                  DropdownMenuItem(value: 7, child: Text('7 أيام')),
                                  DropdownMenuItem(value: 14, child: Text('14 يوماً')),
                                ],
                                onChanged: (v) => setState(() => _warnDays = v ?? 7),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        FilledButton(onPressed: _saveSettings, child: const Text('حفظ سياسة الحفظ')),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _sendReminder,
                              icon: const Icon(Icons.notifications_active_outlined, size: 18),
                              label: const Text('إرسال تذكير نسخة احتياطية'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _cleanup,
                              icon: const Icon(Icons.cleaning_services_outlined, size: 18, color: AppColors.danger),
                              label: const Text('تنظيف المنتهية', style: TextStyle(color: AppColors.danger)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const SectionHeader(title: 'هيكل النسخة الاحتياطية المؤرشفة (حسب اليوم والفرع)'),
                const SizedBox(height: 8),
                if (_archive.isEmpty)
                  const EmptyState(icon: Icons.folder_open_outlined, message: 'لا توجد ملفات مؤرشفة حالياً')
                else
                  ..._archive.entries.map((dateEntry) {
                    final dateKey = dateEntry.key;
                    final branches = (dateEntry.value as Map<String, dynamic>?) ?? {};
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.folder_rounded, color: AppColors.warning, size: 20),
                                const SizedBox(width: 6),
                                Text('اليوم: $dateKey', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                              ],
                            ),
                            const Divider(height: 14),
                            ...branches.entries.map((branchEntry) {
                              final branchName = branchEntry.key;
                              final files = (branchEntry.value as List<dynamic>? ?? []);
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('  ↳ الفرع: $branchName (${files.length})', style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primaryDark)),
                                    ...files.map((f) {
                                      final m = f as Map<String, dynamic>;
                                      return Padding(
                                        padding: const EdgeInsetsDirectional.only(start: 16, top: 4),
                                        child: Text(
                                          '• ${m['ticket_number']} | ${m['file_name']} (${_fmtBytes((m['size_bytes'] ?? 0) as int)})\n'
                                          '  طلبها: ${m['requested_by']} • قبلها: ${m['accepted_by']} • الفني: ${m['technician_name']}',
                                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                        ),
                                      );
                                    }),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}
