import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Rounded square emblem displaying the 3D wireframe cube and vessel bow icon.
class MarineInspectLogo extends StatelessWidget {
  const MarineInspectLogo({
    super.key,
    this.size = 84,
    this.borderRadius = 22,
    this.backgroundColor = AppColors.marineBadgeFill,
    this.borderColor,
    this.boxShadow,
  });

  final double size;
  final double borderRadius;
  final Color backgroundColor;
  final Color? borderColor;
  final List<BoxShadow>? boxShadow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
        boxShadow: boxShadow,
      ),
      child: Center(
        child: SizedBox(
          width: size * 0.56,
          height: size * 0.56,
          child: CustomPaint(painter: _MarineInspectMarkPainter()),
        ),
      ),
    );
  }
}

class _MarineInspectMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    final Paint cubePaint = Paint()
      ..color = AppColors.cyanBright
      ..style = PaintingStyle.stroke
      ..strokeWidth = (size.width * 0.065).clamp(1.6, 3.2)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Isometric hexagon vertices for the 3D digital-twin cube frame.
    final Offset top = Offset(w * 0.50, h * 0.05);
    final Offset topRight = Offset(w * 0.90, h * 0.27);
    final Offset bottomRight = Offset(w * 0.90, h * 0.72);
    final Offset bottom = Offset(w * 0.50, h * 0.94);
    final Offset bottomLeft = Offset(w * 0.10, h * 0.72);
    final Offset topLeft = Offset(w * 0.10, h * 0.27);
    final Offset center = Offset(w * 0.50, h * 0.49);

    final Path outerHexagon = Path()
      ..moveTo(top.dx, top.dy)
      ..lineTo(topRight.dx, topRight.dy)
      ..lineTo(bottomRight.dx, bottomRight.dy)
      ..lineTo(bottom.dx, bottom.dy)
      ..lineTo(bottomLeft.dx, bottomLeft.dy)
      ..lineTo(topLeft.dx, topLeft.dy)
      ..close();

    canvas.drawPath(outerHexagon, cubePaint);

    // Inner isometric cube edges behind the vessel bow silhouette.
    canvas.drawLine(topLeft, center, cubePaint);
    canvas.drawLine(topRight, center, cubePaint);
    canvas.drawLine(center, Offset(w * 0.50, h * 0.62), cubePaint);

    final Paint vesselPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    // Stylized front-facing ship bridge & hull seated inside the cube base.
    final Path vesselPath = Path()
      // Superstructure / bridge
      ..moveTo(w * 0.38, h * 0.50)
      ..lineTo(w * 0.62, h * 0.50)
      ..lineTo(w * 0.66, h * 0.60)
      ..lineTo(w * 0.78, h * 0.60)
      // Right hull taper
      ..lineTo(w * 0.67, h * 0.80)
      ..lineTo(w * 0.50, h * 0.86)
      // Left hull taper
      ..lineTo(w * 0.33, h * 0.80)
      ..lineTo(w * 0.22, h * 0.60)
      ..lineTo(w * 0.34, h * 0.60)
      ..close();

    canvas.drawPath(vesselPath, vesselPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
