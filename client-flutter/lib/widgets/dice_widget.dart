import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class DiceWidget extends StatefulWidget {
  final int? value;
  final double size;
  final String skin;
  const DiceWidget({
    super.key,
    this.value,
    this.size = 60,
    this.skin = 'classic',
  });

  @override
  State<DiceWidget> createState() => DiceWidgetState();
}

class DiceWidgetState extends State<DiceWidget>
    with SingleTickerProviderStateMixin {
  int _displayValue = 0;
  int? _target;
  Timer? _landing;
  static const _duration = Duration(milliseconds: 660);
  late final _roll = AnimationController(vsync: this, duration: _duration);
  late final _size = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.05), weight: 40),
    TweenSequenceItem(tween: Tween(begin: 1.05, end: .96), weight: 35),
    TweenSequenceItem(tween: Tween(begin: .96, end: 1.025), weight: 12),
    TweenSequenceItem(tween: Tween(begin: 1.025, end: 1.0), weight: 13),
  ]).animate(_roll);

  int get displayValue => _displayValue;

  @override
  void initState() {
    super.initState();
    _displayValue = widget.value ?? 0;
  }

  @override
  void didUpdateWidget(DiceWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_target == null &&
        widget.value != null &&
        widget.value != oldWidget.value) {
      _displayValue = widget.value!;
    }
  }

  @override
  void dispose() {
    _landing?.cancel();
    _roll.dispose();
    super.dispose();
  }

  void setValue(int v) {
    if (!mounted) return;
    _landing?.cancel();
    _roll.reset();
    setState(() {
      _target = null;
      _displayValue = v;
    });
  }

  void startRoll(int finalValue, VoidCallback onDone) {
    _landing?.cancel();
    void land() {
      if (!mounted) return;
      setValue(finalValue);
      onDone();
    }

    if (MediaQuery.disableAnimationsOf(context)) {
      land();
      return;
    }
    setState(() => _target = finalValue);
    _roll.forward(from: 0);
    // Game input must unlock even if this subtree temporarily stops ticking.
    _landing = Timer(_duration, land);
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
    scale: _size,
    child: SizedBox.square(
      dimension: widget.size,
      child: CustomPaint(
        painter: _DicePainter(_displayValue, _target, widget.skin, _roll),
      ),
    ),
  );
}

/// A rigid cube. Opposite faces always sum to seven, including mid-roll.
class _DicePainter extends CustomPainter {
  final int value;
  final int? target;
  final String skin;
  final Animation<double> roll;
  _DicePainter(this.value, this.target, this.skin, this.roll)
    : super(repaint: roll);

  static const _quarter = math.pi / 2;
  static const _angles = <(double, double)>[
    (0, 0),
    (0, 0),
    (-_quarter, 0),
    (0, -_quarter),
    (0, _quarter),
    (_quarter, 0),
    (0, math.pi),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final palette = _DiceSkinPalette.from(skin);
    final s = size.shortestSide;
    final t = target == null ? 1.0 : roll.value;
    final arc = (t / .75).clamp(0.0, 1.0);
    final rebound = ((t - .75) / .25).clamp(0.0, 1.0);
    final lift = 4 * arc * (1 - arc) + .15 * math.sin(math.pi * rebound);
    final tilt = 1 - Curves.easeOutCubic.transform(arc);
    final result = (target ?? value).clamp(0, 6);
    final (startPitch, startYaw) = _angles[value.clamp(0, 6)];
    final (endPitch, endYaw) = _angles[result];
    final pitch = endPitch + (startPitch - endPitch) * tilt;
    final yaw = endYaw + (startYaw - endYaw) * tilt;
    final side = s * (.68 - .13 * lift);
    final center = size.center(Offset.zero);
    canvas.drawOval(
      Rect.fromCenter(
        center: center.translate(0, .40 * s),
        width: side * (1 - .26 * lift),
        height: s * .14,
      ),
      Paint()
        ..color = palette.shadow.withValues(
          alpha: palette.shadow.a * (1 - .65 * lift),
        )
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * .035),
    );

    canvas.save();
    canvas.translate(center.dx, center.dy - s * (.02 + .17 * lift));
    canvas.scale(side);
    final rotation = Matrix4.identity()
      ..setEntry(3, 2, -.14)
      ..rotateZ(
        .56 * math.sin(tilt * math.pi) + .08 * math.sin(2 * math.pi * rebound),
      )
      ..rotateX(-.22 + 2 * math.pi * tilt)
      ..rotateY(-.26 - 4 * math.pi * tilt)
      ..rotateX(pitch)
      ..rotateY(yaw);

    for (var face = 1; face <= 6; face++) {
      final (x, y) = _angles[face];
      final plane = rotation.clone()
        ..rotateY(-y)
        ..rotateX(-x);
      final facing = plane.entry(2, 2);
      if (facing <= .07) continue;
      plane.translateByDouble(0, 0, .5, 1);
      canvas.save();
      canvas.transform(plane.storage);
      canvas.scale(.0125);
      canvas.translate(-50, -50);
      final shade = .35 * (1 - facing) + .17 * plane.entry(0, 2);
      _paintFace(
        canvas,
        result == 0 && face == 1 ? 0 : face,
        palette,
        shade.clamp(0.0, .46),
      );
      canvas.restore();
    }
    canvas.restore();
  }

  void _paintFace(
    Canvas canvas,
    int value,
    _DiceSkinPalette palette,
    double shade,
  ) {
    const size = Size.square(100);
    final paint = Paint()..isAntiAlias = true;
    final s = size.shortestSide;
    final pad = s * 0.10;
    final left = (size.width - s) / 2 + pad;
    final top = (size.height - s) / 2 + pad;
    final right = (size.width + s) / 2 - pad;
    final bottom = (size.height + s) / 2 - pad;
    final cw = right - left;
    final ch = bottom - top;
    final rad = cw * 0.11;
    final r = Rect.fromLTRB(left, top, right, bottom);

    // A narrow bevel closes the seams between adjacent faces.
    paint.color = Color.lerp(palette.rim, Colors.black, .25)!;
    canvas.drawRRect(RRect.fromRectXY(r.inflate(.35), 3, 3), paint);

    paint.color = Colors.white;
    // Face with selected skin gradient
    paint.shader = ui.Gradient.linear(
      Offset(left, top),
      Offset(right, bottom),
      palette.face,
      _evenColorStops(palette.face.length),
    );
    canvas.drawRRect(RRect.fromRectXY(r, rad, rad), paint);
    paint.shader = null;

    if ((palette.innerGlow.a * 255).round() > 0) {
      paint.shader = ui.Gradient.radial(
        Offset(left + cw * 0.30, top + ch * 0.22),
        cw * 0.92,
        [palette.innerGlow, Colors.transparent],
      );
      canvas.drawRRect(RRect.fromRectXY(r.deflate(s * 0.02), rad, rad), paint);
      paint.shader = null;
    }

    // Rim
    paint.style = PaintingStyle.stroke;
    paint.strokeWidth = s * 0.035;
    paint.color = palette.rim;
    canvas.drawRRect(RRect.fromRectXY(r, rad, rad), paint);
    paint.style = PaintingStyle.fill;

    if (shade > 0) {
      paint.color = Colors.black.withValues(alpha: shade);
      canvas.drawRRect(RRect.fromRectXY(r, 3, 3), paint);
    }
    if (value < 1 || value > 6) {
      final cx = left + cw / 2;
      final cy = top + ch / 2;
      paint.color = palette.pip.withAlpha(190);
      final crown = Path()
        ..moveTo(cx - cw * 0.26, cy + ch * 0.15)
        ..lineTo(cx - cw * 0.20, cy - ch * 0.18)
        ..lineTo(cx - cw * 0.07, cy + ch * 0.02)
        ..lineTo(cx, cy - ch * 0.24)
        ..lineTo(cx + cw * 0.07, cy + ch * 0.02)
        ..lineTo(cx + cw * 0.20, cy - ch * 0.18)
        ..lineTo(cx + cw * 0.26, cy + ch * 0.15)
        ..close();
      canvas.drawPath(crown, paint);
      paint.color = palette.pip;
      canvas.drawRRect(
        RRect.fromRectXY(
          Rect.fromCenter(
            center: Offset(cx, cy + ch * 0.20),
            width: cw * 0.54,
            height: ch * 0.10,
          ),
          3,
          3,
        ),
        paint,
      );
      paint.style = PaintingStyle.fill;
      return;
    }

    // Pips
    final pr = cw * 0.092;
    final lx = left + cw * 0.30;
    final rx = right - cw * 0.30;
    final ty = top + ch * 0.30;
    final by = bottom - ch * 0.30;
    final mx = left + cw / 2;
    final my = top + ch / 2;

    void pip(double x, double y) {
      paint.color = palette.pipShadow;
      canvas.drawCircle(Offset(x + pr * 0.20, y + pr * 0.22), pr * 1.08, paint);
      paint.color = palette.pip;
      canvas.drawCircle(Offset(x, y), pr, paint);
      paint.color = Colors.white.withAlpha(palette.highlightAlpha);
      canvas.drawCircle(Offset(x - pr * 0.30, y - pr * 0.34), pr * 0.28, paint);
    }

    if (value == 1 || value == 3 || value == 5) pip(mx, my);
    if (value >= 2) {
      pip(lx, ty);
      pip(rx, by);
    }
    if (value >= 4) {
      pip(rx, ty);
      pip(lx, by);
    }
    if (value == 6) {
      pip(lx, my);
      pip(rx, my);
    }
  }

  @override
  bool shouldRepaint(_DicePainter old) =>
      old.value != value || old.skin != skin || old.target != target;
}

List<double> _evenColorStops(int count) {
  if (count <= 1) return const [0.0];
  return List<double>.generate(count, (i) => i / (count - 1));
}

class _DiceSkinPalette {
  final List<Color> face;
  final Color rim;
  final Color pip;
  final Color pipShadow;
  final Color shadow;
  final Color innerGlow;
  final int highlightAlpha;

  const _DiceSkinPalette({
    required this.face,
    required this.rim,
    required this.pip,
    required this.pipShadow,
    required this.shadow,
    required this.innerGlow,
    required this.highlightAlpha,
  });

  factory _DiceSkinPalette.from(String skin) {
    switch (skin.toLowerCase()) {
      case 'royal':
        return const _DiceSkinPalette(
          face: [Color(0xFFFFF08A), Color(0xFFFFB11B), Color(0xFFB86100)],
          rim: Color(0xFFFFF2A4),
          pip: Color(0xFF714000),
          pipShadow: Color(0x77421E00),
          shadow: Color(0x773B1600),
          innerGlow: Color(0x55FFFFFF),
          highlightAlpha: 190,
        );
      case 'neon':
        return const _DiceSkinPalette(
          face: [Color(0xFF10205E), Color(0xFF07102D), Color(0xFF00C9FF)],
          rim: Color(0xFF43F4FF),
          pip: Color(0xFF7DFFFF),
          pipShadow: Color(0xAA001A3D),
          shadow: Color(0xAA000000),
          innerGlow: Color(0x5538D7FF),
          highlightAlpha: 210,
        );
      case 'ruby':
        return const _DiceSkinPalette(
          face: [Color(0xFFFF7272), Color(0xFFD31622), Color(0xFF6A0612)],
          rim: Color(0xFFFFD866),
          pip: Color(0xFFFFE17C),
          pipShadow: Color(0x99470000),
          shadow: Color(0x883B0000),
          innerGlow: Color(0x44FFFFFF),
          highlightAlpha: 185,
        );
      case 'emerald':
        return const _DiceSkinPalette(
          face: [Color(0xFF70FF90), Color(0xFF0EA63D), Color(0xFF064B21)],
          rim: Color(0xFFFFD866),
          pip: Color(0xFFFFEA7A),
          pipShadow: Color(0x88320700),
          shadow: Color(0x88200500),
          innerGlow: Color(0x44FFFFFF),
          highlightAlpha: 185,
        );
      case 'cosmic':
        return const _DiceSkinPalette(
          face: [Color(0xFFB95DFF), Color(0xFF48109A), Color(0xFF13072C)],
          rim: Color(0xFFFF5CFF),
          pip: Color(0xFFFFD866),
          pipShadow: Color(0xAA17002C),
          shadow: Color(0xAA000000),
          innerGlow: Color(0x55FFFFFF),
          highlightAlpha: 215,
        );
      case 'classic':
      default:
        return const _DiceSkinPalette(
          face: [Color(0xFFFFFDF4), Color(0xFFEADFC0)],
          rim: goldColor,
          pip: Color(0xFF8B0000),
          pipShadow: Color(0x55280000),
          shadow: Color(0x55000000),
          innerGlow: Color(0x00FFFFFF),
          highlightAlpha: 130,
        );
    }
  }
}
