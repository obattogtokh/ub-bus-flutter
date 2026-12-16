import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Ultra-lightweight directional bus marker painted in a single Canvas pass
/// wrapped in a [RepaintBoundary] (no GPU blur shadow overdraw).
class DirectionalBusMarker extends StatelessWidget {
  final Color color;
  final String label;
  final double? headingDegrees;
  final VoidCallback onTap;
  final bool iconOnly;

  const DirectionalBusMarker({
    super.key,
    required this.color,
    required this.label,
    required this.headingDegrees,
    required this.onTap,
    this.iconOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: MediaQuery.withClampedTextScaling(
        minScaleFactor: 0.85,
        maxScaleFactor: 1.0,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox.square(
                dimension: iconOnly ? 24 : 34,
                child: FittedBox(
                  child: CustomPaint(
                    size: const Size(34, 34),
                    painter: _BusIconCanvasPainter(
                      color: color,
                      headingRadians: headingDegrees != null
                          ? headingDegrees! * math.pi / 180.0
                          : null,
                    ),
                  ),
                ),
              ),
              if (!iconOnly)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xEE0F172A),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: color, width: 1.1),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BusIconCanvasPainter extends CustomPainter {
  final Color color;
  final double? headingRadians;

  const _BusIconCanvasPainter({
    required this.color,
    required this.headingRadians,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2 + 1;

    canvas.save();
    canvas.translate(cx, cy);
    if (headingRadians != null) {
      canvas.rotate(headingRadians!);
    }

    // Subtle crisp drop ring (cheap solid fill, no expensive blur filter)
    canvas.drawCircle(
      const Offset(0, 1.5),
      12.5,
      Paint()..color = const Color(0x55000000),
    );

    // Direction chevron arrow tip pointing North (0 rad)
    if (headingRadians != null) {
      final arrow = Path()
        ..moveTo(0, -17.5)
        ..lineTo(6.5, -8.5)
        ..lineTo(-6.5, -8.5)
        ..close();
      canvas.drawPath(arrow, Paint()..color = color);
      canvas.drawPath(
        arrow,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // Main bus badge circle
    canvas.drawCircle(Offset.zero, 11.5, Paint()..color = color);
    canvas.drawCircle(
      Offset.zero,
      11.5,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Minimal crisp bus silhouette inside the badge (zero icon font lookup!)
    final bodyRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-5, -5.5, 10, 11),
      const Radius.circular(2.2),
    );
    canvas.drawRRect(bodyRect, Paint()..color = Colors.white);

    final windshield = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-3.6, -4.0, 7.2, 4.2),
      const Radius.circular(1.0),
    );
    canvas.drawRRect(windshield, Paint()..color = color);

    final lampPaint = Paint()..color = color;
    canvas.drawCircle(const Offset(-2.6, 2.8), 1.0, lampPaint);
    canvas.drawCircle(const Offset(2.6, 2.8), 1.0, lampPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(_BusIconCanvasPainter old) =>
      old.color != color || old.headingRadians != headingRadians;
}
