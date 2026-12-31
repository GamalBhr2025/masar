import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

/// Reusable Arabic Voice-to-Text assistant button placed inside key input fields.
/// Opens a clean guided dictation sheet compatible with the device's built-in
/// Arabic keyboard microphone without bloating the APK or crashing on older phones.
class VoiceInputButton extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onSubmitted;

  const VoiceInputButton({
    super.key,
    required this.controller,
    this.hint = 'اضغط على ميكروفون لوحة المفاتيح للتحدث بالعربية',
    this.onSubmitted,
  });

  Future<void> _openVoiceSheet(BuildContext context) async {
    final draft = TextEditingController(text: controller.text);
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.primarySoft,
                  child: Icon(Icons.mic_rounded, color: AppColors.primaryDark),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'المساعد الصوتي للكتابة (عربي)',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(hint, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            const SizedBox(height: 10),
            TextField(
              controller: draft,
              autofocus: true,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'ابدأ الإملاء الصوتي الآن...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, draft.text.trim()),
              icon: const Icon(Icons.check_rounded),
              label: const Text('إدراج النص'),
            ),
          ],
        ),
      ),
    );
    if (result != null && result.isNotEmpty) {
      controller.text = result;
      onSubmitted?.call(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'إملاء صوتي للكتابة',
      onPressed: () => _openVoiceSheet(context),
      icon: const Icon(Icons.mic_none_rounded, color: AppColors.primary),
    );
  }
}
