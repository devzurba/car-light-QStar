import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';

/// The signature element: a stylized pair of daytime-running-light bars that
/// render the *actual* current state — the white↔amber blend, the brightness,
/// and whether the strip is on. It's the one bold thing on the screen; the
/// rest of the UI stays quiet around it.
class HeadlightPreview extends StatelessWidget {
  const HeadlightPreview({
    super.key,
    required this.amber, // 0..100
    required this.brightness, // 5..100
    required this.on,
  });

  final int amber;
  final int brightness;
  final bool on;

  Color get _blend {
    final t = amber / 100.0;
    return Color.lerp(AppTheme.white, AppTheme.amber, t)!;
  }

  @override
  Widget build(BuildContext context) {
    final intensity = on ? (brightness / 100.0).clamp(0.06, 1.0) : 0.0;
    final glow = _blend.withValues(alpha: intensity);

    return AspectRatio(
      aspectRatio: 16 / 7,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            colors: [Color(0xFF0E1116), Color(0xFF05060A)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          border: Border.all(color: AppTheme.hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // ambient glow behind the bars
            Positioned.fill(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: intensity,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      radius: 1.1,
                      colors: [glow.withValues(alpha: 0.35), Colors.transparent],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
              child: Row(
                children: [
                  Expanded(child: _Bar(color: glow, mirror: false)),
                  const SizedBox(width: 26),
                  Expanded(child: _Bar(color: glow, mirror: true)),
                ],
              ),
            ),
            Positioned(
              left: 16,
              top: 12,
              child: Text(
                on ? '$brightness%' : 'OFF',
                style: TextStyle(
                  color: on ? AppTheme.textPrimary : AppTheme.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1,
                ),
              ),
            ),
            Positioned(
              right: 16,
              top: 12,
              child: Text(
                amber == 0
                    ? 'WHITE'
                    : amber == 100
                        ? 'AMBER'
                        : '${100 - amber}/$amber',
                style: const TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A single curved DRL light bar.
class _Bar extends StatelessWidget {
  const _Bar({required this.color, required this.mirror});
  final Color color;
  final bool mirror;

  @override
  Widget build(BuildContext context) {
    return Transform(
      alignment: Alignment.center,
      transform: mirror ? Matrix4.rotationY(math.pi) : Matrix4.identity(),
      child: CustomPaint(painter: _BarPainter(color), child: const SizedBox.expand()),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height * 0.65)
      ..quadraticBezierTo(size.width * 0.5, 0, size.width, size.height * 0.15)
      ..lineTo(size.width, size.height * 0.45)
      ..quadraticBezierTo(
          size.width * 0.5, size.height * 0.32, 0, size.height)
      ..close();

    final base = Paint()..color = const Color(0xFF1C2128);
    canvas.drawPath(path, base);

    if (color.a > 0.02) {
      final lit = Paint()
        ..color = color
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      canvas.drawPath(path, lit);
      final core = Paint()
        ..color = color.withValues(alpha: math.min(1.0, color.a + 0.25));
      canvas.drawPath(path, core);
    }
  }

  @override
  bool shouldRepaint(covariant _BarPainter old) => old.color != color;
}
