import 'package:flutter/material.dart';

import '../core/app_theme.dart';

/// A static footer. Each contour is relative to the available width and height.
class BrandWaves extends StatelessWidget {
  const BrandWaves({super.key, this.subtle = false});

  final bool subtle;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: CustomPaint(
        painter: _WavePainter(subtle),
        child: const SizedBox.expand(),
      ),
    ),
  );
}

class _WavePainter extends CustomPainter {
  const _WavePainter(this.subtle);
  final bool subtle;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (size.isEmpty) return;
    void layer(Path path, List<Color> colors, double opacity) {
      path
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              for (final c in colors)
                c.withValues(alpha: subtle ? .055 : opacity),
            ],
          ).createShader(Offset.zero & size),
      );
    }

    layer(
      Path()
        ..moveTo(0, h * .85)
        ..cubicTo(w * .39, h * .78, w * .62, -h * .10, w, h * .046),
      const [primaryBlue, waveBlue],
      .78,
    );
    layer(
      Path()
        ..moveTo(0, h * .44)
        ..cubicTo(w * .35, h * .17, w * .61, h * .87, w, h * .30),
      const [brandTeal, waveBlue],
      .74,
    );
    layer(
      Path()
        ..moveTo(0, h * .85)
        ..cubicTo(w * .18, h * .78, w * .30, h * .62, w * .427, h * .48)
        ..cubicTo(w * .65, h * .59, w * .83, h * .64, w, h * .30),
      const [brightTeal, waveBlue],
      .92,
    );
  }

  @override
  bool shouldRepaint(_WavePainter oldDelegate) => oldDelegate.subtle != subtle;
}
