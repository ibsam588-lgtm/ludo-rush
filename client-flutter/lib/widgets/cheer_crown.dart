import 'package:flutter/material.dart';

/// A shared crown for the lobby and winner portrait on every platform.
class CheerCrownPainter extends CustomPainter {
  const CheerCrownPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..isAntiAlias = true;
    final path = Path()
      ..moveTo(size.width * 0.05, size.height * 0.82)
      ..lineTo(size.width * 0.20, size.height * 0.34)
      ..lineTo(size.width * 0.38, size.height * 0.66)
      ..lineTo(size.width * 0.52, size.height * 0.10)
      ..lineTo(size.width * 0.66, size.height * 0.66)
      ..lineTo(size.width * 0.84, size.height * 0.34)
      ..lineTo(size.width * 0.95, size.height * 0.82)
      ..close();
    p.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFFFFF795), Color(0xFFFFB000), Color(0xFFD46A00)],
    ).createShader(Offset.zero & size);
    canvas.drawPath(path, p);
    p
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white.withAlpha(210);
    canvas.drawPath(path, p);
    p
      ..style = PaintingStyle.fill
      ..color = const Color(0xFFFFF8A6);
    for (final c in [
      Offset(size.width * 0.20, size.height * 0.28),
      Offset(size.width * 0.52, size.height * 0.08),
      Offset(size.width * 0.84, size.height * 0.28),
    ]) {
      canvas.drawCircle(c, size.width * 0.065, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
