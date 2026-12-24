import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../data/token_style.dart';
import '../theme/app_theme.dart';

/// Same painter for the shop and both live boards. Coordinates are in token radii.
void paintToken(
  Canvas canvas,
  Offset center,
  double radius,
  Color color,
  TokenStyle style,
) {
  final edge = Color.lerp(color, Colors.black, .64)!;
  final lit = Color.lerp(color, Colors.white, .67)!;
  const gold = Color(0xFFFFD24C);
  const hot = Color(0xFFFFF9CF);
  final outline = Paint()
    ..color = edge
    ..style = PaintingStyle.stroke
    ..strokeWidth = .11
    ..strokeJoin = StrokeJoin.round;
  final lacquer = Paint()
    ..shader = RadialGradient(
      center: const Alignment(-.38, -.58),
      radius: .84,
      colors: [lit, color, edge],
      stops: const [0, .46, 1],
    ).createShader(const Rect.fromLTRB(-1, -1, 1, 1));
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.scale(radius);
  // A light surround separates the silhouette from same-color home lanes.
  canvas.drawOval(
    const Rect.fromLTRB(-.87, .50, .87, .99),
    Paint()..color = edge,
  );
  canvas.drawOval(
    const Rect.fromLTRB(-.84, .43, .84, .88),
    Paint()..color = gold,
  );
  canvas.drawOval(const Rect.fromLTRB(-.77, .37, .77, .78), lacquer);
  void fill(Path path, Paint paint) {
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .2
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white.withAlpha(200),
    );
    canvas.drawPath(path, paint);
    canvas.drawPath(path, outline);
  }

  switch (style) {
    case TokenStyle.crown:
      final body = Path()
        ..moveTo(-.75, -.55)
        ..lineTo(.75, -.55)
        ..quadraticBezierTo(.34, 0, .66, .55)
        ..quadraticBezierTo(0, .82, -.66, .55)
        ..quadraticBezierTo(-.34, 0, -.75, -.55)
        ..close();
      fill(body, lacquer);
      final crown = Path()
        ..moveTo(-.63, -.28)
        ..lineTo(-.88, -1.02)
        ..lineTo(-.37, -.69)
        ..lineTo(0, -1.24)
        ..lineTo(.37, -.69)
        ..lineTo(.88, -1.02)
        ..lineTo(.63, -.28)
        ..quadraticBezierTo(0, -.12, -.63, -.28)
        ..close();
      fill(
        crown,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFFF49C18), hot, gold],
          ).createShader(const Rect.fromLTRB(-.9, -1.2, .9, -.2)),
      );
      canvas.drawCircle(const Offset(0, -.61), .16, Paint()..color = color);
      canvas.drawOval(
        const Rect.fromLTRB(-.42, -.03, -.22, .35),
        Paint()..color = hot,
      );
    case TokenStyle.comet:
      final flame = Path()
        ..moveTo(-.83, -1.20)
        ..quadraticBezierTo(-.30, -.67, .37, -.62)
        ..lineTo(.14, -1.02)
        ..quadraticBezierTo(1.2, -.58, .74, .31)
        ..cubicTo(.21, 1.14, -.99, .58, -.83, -1.20)
        ..close();
      fill(flame, Paint()..color = gold);
      canvas.drawCircle(const Offset(.08, -.05), .73, lacquer);
      canvas.drawCircle(const Offset(.08, -.05), .73, outline);
      final star = Path();
      for (var i = 0; i < 8; i++) {
        final point =
            Offset.fromDirection(i * math.pi / 4, i.isEven ? .52 : .18) +
            const Offset(.08, -.05);
        if (i == 0) {
          star.moveTo(point.dx, point.dy);
        } else {
          star.lineTo(point.dx, point.dy);
        }
      }
      canvas.drawPath(star..close(), Paint()..color = hot);
    case TokenStyle.gem:
      const vertices = [
        Offset(-.52, -1),
        Offset(.52, -1),
        Offset(.96, -.37),
        Offset(0, .66),
        Offset(-.96, -.37),
      ];
      fill(Path()..addPolygon(vertices, true), lacquer);
      final facet = Paint()..color = Colors.white.withAlpha(119);
      canvas.drawPath(
        Path()..addPolygon(const [
          Offset(-.52, -1),
          Offset(0, -1),
          Offset(-.4, -.35),
          Offset(-.96, -.37),
        ], true),
        facet,
      );
      canvas.drawPath(
        Path()..addPolygon(const [
          Offset(-.4, -.35),
          Offset(.4, -.35),
          Offset(0, .66),
        ], true),
        Paint()..color = color,
      );
      canvas.drawPath(
        Path()..addPolygon(const [
          Offset(.4, -.35),
          Offset(.96, -.37),
          Offset(0, .66),
        ], true),
        Paint()..color = edge.withAlpha(155),
      );
      canvas.drawLine(
        vertices.first,
        const Offset(-.4, -.35),
        Paint()
          ..color = hot
          ..strokeWidth = .08,
      );
      canvas.drawLine(
        vertices.last,
        vertices[2],
        Paint()
          ..color = hot
          ..strokeWidth = .08,
      );
    case TokenStyle.classic:
      break; // Rendered with the game's original token sprites.
  }
  canvas.restore();
}

class TokenPreview extends StatelessWidget {
  final TokenStyle style;
  const TokenPreview(this.style, {super.key});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 42,
    child: style == TokenStyle.classic
        ? Image.asset(
            'assets/images/rush/rush_goti_red_mobile_v1.png',
            fit: BoxFit.contain,
          )
        : CustomPaint(painter: _TokenPreviewPainter(style)),
  );
}

class _TokenPreviewPainter extends CustomPainter {
  final TokenStyle style;
  const _TokenPreviewPainter(this.style);

  @override
  void paint(Canvas canvas, Size size) => paintToken(
    canvas,
    size.center(Offset.zero),
    size.shortestSide * .38,
    boardRed,
    style,
  );
  @override
  bool shouldRepaint(_TokenPreviewPainter old) => old.style != style;
}
