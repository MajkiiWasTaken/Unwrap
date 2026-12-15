import 'package:flutter/material.dart';

class UnwrapLogo extends StatelessWidget {
  const UnwrapLogo({super.key, required this.color, this.size = 88});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _GiftPainter(color));
}

class _GiftPainter extends CustomPainter {
  const _GiftPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(22, 48)
        ..lineTo(22, 85)
        ..lineTo(78, 85)
        ..lineTo(78, 48)
        ..moveTo(50, 48)
        ..lineTo(50, 85),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(17, 35, 66, 13),
        const Radius.circular(3),
      ),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(50, 35)
        ..cubicTo(10, 35, 25, 0, 42, 21)
        ..lineTo(50, 35)
        ..cubicTo(90, 35, 75, 0, 58, 21)
        ..lineTo(50, 35),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GiftPainter oldDelegate) =>
      oldDelegate.color != color;
}
