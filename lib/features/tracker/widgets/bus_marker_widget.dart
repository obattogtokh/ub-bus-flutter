import 'dart:math' as math;

import 'package:flutter/material.dart';

class DirectionalBusMarker extends StatelessWidget {
  final Color color;
  final String label;
  final double? headingDegrees;
  final VoidCallback onTap;

  const DirectionalBusMarker({
    super.key,
    required this.color,
    required this.label,
    required this.headingDegrees,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radians = (headingDegrees ?? 0) * math.pi / 180.0;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.rotate(
            angle: radians,
            child: SizedBox(
              width: 34,
              height: 36,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (headingDegrees != null)
                    Positioned(
                      top: 0,
                      child: CustomPaint(
                        size: const Size(14, 10),
                        painter: _ArrowTipPainter(color),
                      ),
                    ),
                  Positioned(
                    bottom: 2,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.2),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x88000000),
                            blurRadius: 6,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.directions_bus_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: const Color(0xEE0F172A),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: color, width: 1.2),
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
        ],
      ),
    );
  }
}

class _ArrowTipPainter extends CustomPainter {
  final Color color;
  const _ArrowTipPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ArrowTipPainter oldDelegate) => oldDelegate.color != color;
}
