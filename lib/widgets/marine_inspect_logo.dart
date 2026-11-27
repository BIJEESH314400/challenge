import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../core/utils/appColor/appColor.dart';

/// App logo: rounded square with a cyan 3D hexagon cube and a white ship bow.
///
/// The three `*Progress` values (0.0 - 1.0) let the splash animate the logo
/// drawing itself. Other screens leave them at 1.0 (fully drawn, static).
class MarineInspectLogo extends StatelessWidget {
  const MarineInspectLogo({
    super.key,
    this.size = 80,
    this.borderRadius = 20,
    this.backgroundColor = AppColors.logoFill,
    this.borderColor = AppColors.logoBorder,
    this.cubeProgress = 1,
    this.innerProgress = 1,
    this.bowProgress = 1,
  });

  final double size;
  final double borderRadius;
  final Color backgroundColor;
  final Color? borderColor;
  final double cubeProgress;
  final double innerProgress;
  final double bowProgress;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: CustomPaint(
        painter: MarineLogoPainter(
          cubeProgress: cubeProgress,
          innerProgress: innerProgress,
          bowProgress: bowProgress,
        ),
      ),
    );
  }
}

/// Draws the logo. Each part is traced along its path up to its progress.
class MarineLogoPainter extends CustomPainter {
  MarineLogoPainter({
    this.cubeProgress = 1,
    this.innerProgress = 1,
    this.bowProgress = 1,
  });

  final double cubeProgress;
  final double innerProgress;
  final double bowProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.width;
    final Offset c = Offset(s / 2, s / 2);
    final double r = s * 0.27;

    // 1. Hexagon cube outline (cyan)
    final List<Offset> hex = List.generate(6, (i) {
      final double a = math.pi / 6 + i * math.pi / 3 - math.pi / 2;
      return Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
    });
    final Paint cube = Paint()
      ..color = AppColors.cyanBright
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.03
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    _drawTraced(canvas, Path()..addPolygon(hex, true), cube, cubeProgress);

    // 2. Inner cube edges (fade in)
    if (innerProgress > 0) {
      final Paint inner = Paint()
        ..color = AppColors.cyanBright.withValues(alpha: 0.45 * innerProgress)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.018;
      final Offset mid = Offset(c.dx, c.dy - r * 0.05);
      canvas.drawLine(hex[5], mid, inner);
      canvas.drawLine(hex[1], mid, inner);
      canvas.drawLine(Offset(c.dx, c.dy - r), mid, inner);
    }

    // 3. Ship bow (white) - hull outline then keel line
    final Paint bow = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.028
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final Offset tip = Offset(c.dx, c.dy - r * 0.62);
    final Path hull = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(c.dx - r * 0.42, c.dy + r * 0.38)
      ..quadraticBezierTo(
          c.dx, c.dy + r * 0.62, c.dx + r * 0.42, c.dy + r * 0.38)
      ..close()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(c.dx, c.dy + r * 0.5);
    _drawTraced(canvas, hull, bow, bowProgress);
  }

  /// Draws only the first [progress] fraction of [path] (line-drawing effect).
  void _drawTraced(Canvas canvas, Path path, Paint paint, double progress) {
    if (progress <= 0) return;
    if (progress >= 1) {
      canvas.drawPath(path, paint);
      return;
    }
    final List<PathMetric> metrics = path.computeMetrics().toList();
    final double total =
        metrics.fold(0.0, (sum, m) => sum + m.length);
    double remaining = total * progress;
    final Path partial = Path();
    for (final PathMetric m in metrics) {
      if (remaining <= 0) break;
      final double len = math.min(remaining, m.length);
      partial.addPath(m.extractPath(0, len), Offset.zero);
      remaining -= len;
    }
    canvas.drawPath(partial, paint);
  }

  @override
  bool shouldRepaint(covariant MarineLogoPainter old) =>
      old.cubeProgress != cubeProgress ||
      old.innerProgress != innerProgress ||
      old.bowProgress != bowProgress;
}
