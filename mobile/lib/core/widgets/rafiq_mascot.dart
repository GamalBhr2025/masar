import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_theme.dart';

/// Minimalist animated vector mascot for "رفيق مسار" (Rafiq Masar).
/// Zero image assets / zero APK bloat, razor-sharp at any DPI, and
/// automatically adapts to the user's active theme primary color.
class RafiqMascot extends StatefulWidget {
  final double size;
  final bool animate;
  final Color? color;

  const RafiqMascot({
    super.key,
    this.size = 44,
    this.animate = true,
    this.color,
  });

  @override
  State<RafiqMascot> createState() => _RafiqMascotState();
}

class _RafiqMascotState extends State<RafiqMascot> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _ctrl.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant RafiqMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    } else if (!widget.animate && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.color ?? Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final pulse = widget.animate ? _ctrl.value : 0.0;
        final dy = (pulse - 0.5) * 3.0;
        return Transform.translate(
          offset: Offset(0, dy),
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: CustomPaint(
              painter: _RafiqPainter(accent: accent, pulse: pulse),
            ),
          ),
        );
      },
    );
  }
}

class _RafiqPainter extends CustomPainter {
  final Color accent;
  final double pulse;

  _RafiqPainter({required this.accent, required this.pulse});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, h / 2);

    // Subtle glowing ring when active
    final haloPaint = Paint()
      ..color = accent.withValues(alpha: 0.14 + (pulse * 0.12))
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, w * (0.46 + pulse * 0.03), haloPaint);

    // Rounded head body
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(w / 2, h * 0.54), width: w * 0.72, height: h * 0.62),
      Radius.circular(w * 0.24),
    );
    final bodyPaint = Paint()
      ..color = accent
      ..style = PaintingStyle.fill;
    canvas.drawRRect(bodyRect, bodyPaint);

    // Small antenna tip (compass/guide dot)
    final stemPaint = Paint()
      ..color = accent
      ..strokeWidth = w * 0.055
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w / 2, h * 0.24), Offset(w / 2, h * 0.13), stemPaint);
    canvas.drawCircle(Offset(w / 2, h * 0.11), w * 0.065, Paint()..color = AppColors.warning);

    // Face visor
    final visorRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(w / 2, h * 0.53), width: w * 0.54, height: h * 0.34),
      Radius.circular(w * 0.13),
    );
    canvas.drawRRect(visorRect, Paint()..color = Colors.white.withValues(alpha: 0.94));

    // Friendly eyes
    final eyePaint = Paint()..color = accent;
    final eyeR = w * 0.055;
    canvas.drawCircle(Offset(w * 0.39, h * 0.50), eyeR, eyePaint);
    canvas.drawCircle(Offset(w * 0.61, h * 0.50), eyeR, eyePaint);

    // Gentle smile arc
    final smilePaint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.045
      ..strokeCap = StrokeCap.round;
    final smileRect = Rect.fromCenter(
      center: Offset(w / 2, h * 0.55),
      width: w * 0.20,
      height: h * 0.12,
    );
    canvas.drawArc(smileRect, 0.25, 2.64, false, smilePaint);
  }

  @override
  bool shouldRepaint(covariant _RafiqPainter old) => old.pulse != pulse || old.accent != accent;
}
