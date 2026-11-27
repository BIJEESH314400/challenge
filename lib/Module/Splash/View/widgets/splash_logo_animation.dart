import 'package:flutter/material.dart';

import '../../../../Widgets/marine_inspect_logo.dart';
import '../../../../core/utils/appColor/appColor.dart';

/// Opening animation for the splash logo:
/// 1. logo box pops in (elastic scale)
/// 2. cyan cube traces itself, inner edges fade in
/// 3. white ship bow draws
/// 4. sonar rings keep pulsing outward behind the logo
class SplashLogoAnimation extends StatelessWidget {
  const SplashLogoAnimation({
    super.key,
    required this.intro,
    required this.pulse,
    this.size = 80,
  });

  /// Runs once, 0 -> 1.
  final Animation<double> intro;

  /// Repeats forever, 0 -> 1.
  final Animation<double> pulse;

  final double size;

  @override
  Widget build(BuildContext context) {
    // Each step uses its own slice (Interval) of the intro timeline.
    final Animation<double> pop = CurvedAnimation(
      parent: intro,
      curve: const Interval(0.0, 0.35, curve: Curves.elasticOut),
    );
    final Animation<double> cube = CurvedAnimation(
      parent: intro,
      curve: const Interval(0.15, 0.55, curve: Curves.easeInOut),
    );
    final Animation<double> inner = CurvedAnimation(
      parent: intro,
      curve: const Interval(0.45, 0.65, curve: Curves.easeOut),
    );
    final Animation<double> bow = CurvedAnimation(
      parent: intro,
      curve: const Interval(0.55, 0.9, curve: Curves.easeInOut),
    );

    final double area = size * 2.4;

    // Takes only the logo's space in the layout; the rings overflow around it
    // so the title spacing stays the same as the design.
    return SizedBox(
      width: size,
      height: size,
      child: OverflowBox(
        maxWidth: area,
        maxHeight: area,
        child: AnimatedBuilder(
        animation: Listenable.merge([intro, pulse]),
        builder: (context, _) {
          return Stack(
            alignment: Alignment.center,
            children: [
              // Sonar rings start once the logo has popped in.
              CustomPaint(
                size: Size(area, area),
                painter: _SonarPainter(
                  progress: pulse.value,
                  opacity: Curves.easeIn
                      .transform((intro.value * 2 - 0.6).clamp(0.0, 1.0)),
                  logoSize: size,
                ),
              ),
              Transform.scale(
                scale: 0.6 + 0.4 * pop.value,
                child: Opacity(
                  opacity: intro.value.clamp(0.0, 0.2) * 5,
                  child: MarineInspectLogo(
                    size: size,
                    borderRadius: size / 4,
                    cubeProgress: cube.value,
                    innerProgress: inner.value,
                    bowProgress: bow.value,
                  ),
                ),
              ),
            ],
          );
        },
        ),
      ),
    );
  }
}

/// Two expanding, fading rings - like a sonar ping from the ship.
class _SonarPainter extends CustomPainter {
  _SonarPainter({
    required this.progress,
    required this.opacity,
    required this.logoSize,
  });

  final double progress;
  final double opacity;
  final double logoSize;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    final Offset center = size.center(Offset.zero);
    final double minR = logoSize * 0.55;
    final double maxR = size.width / 2;

    for (final double offset in const [0.0, 0.5]) {
      final double t = (progress + offset) % 1.0;
      final double radius = minR + (maxR - minR) * t;
      final Paint ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = AppColors.cyanBright
            .withValues(alpha: (1 - t) * 0.35 * opacity);
      canvas.drawCircle(center, radius, ring);
    }
  }

  @override
  bool shouldRepaint(covariant _SonarPainter old) =>
      old.progress != progress || old.opacity != opacity;
}
