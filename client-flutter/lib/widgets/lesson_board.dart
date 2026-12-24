part of 'play_lesson.dart';

/// A magnified stretch of the classic track. Blue enters at index 14, then
/// encounters the next safe star eight spaces later at 22.
class _LessonBoard extends StatelessWidget {
  final _Round round;
  final _Phase phase;
  final bool wrong;
  final Animation<double> motion;
  final ValueChanged<bool> onChoice;
  const _LessonBoard({
    required this.round,
    required this.phase,
    required this.wrong,
    required this.motion,
    required this.onChoice,
  });

  bool get _home => round == _Round.home;
  bool get _safe => round == _Round.safety;
  bool get _choose => phase == _Phase.choose;
  static const _blueYard = Offset(1, 1.87);
  static const _redYard = Offset(3, 1.87);

  Offset _square(int index) {
    if (_home) return Offset(index - 52.5, 2);
    if (index <= 18) return Offset(index - 13.5, .5);
    if (index <= 21) return Offset(4.5, index - 17.5);
    return Offset(25.5 - index, 3.5);
  }

  Offset _hop(Offset from, Offset to, double fraction, double arc) {
    final t = fraction.clamp(0.0, 1.0);
    return Offset.lerp(from, to, Curves.easeInOut.transform(t))! -
        Offset(0, math.sin(math.pi * t) * arc);
  }

  Offset _active(double progress) {
    if (round == _Round.entry)
      return _hop(_blueYard, _square(14), progress, .24);
    final start = _home
        ? 55
        : _safe
        ? 19
        : 14;
    final steps = round.die;
    final travel =
        math.min(
          1.0,
          progress /
              (_home
                  ? .98
                  : _safe
                  ? .88
                  : .60),
        ) *
        steps;
    final i = travel.floor().clamp(0, steps - 1);
    final pos = _hop(
      _square(start + i),
      _square(start + i + 1),
      travel - i,
      _home ? .45 : .21,
    );
    return _safe ? pos.translate(-.20 * progress, 0) : pos;
  }

  Offset _red(double progress) {
    if (_safe) return _square(22).translate(.20, 0);
    if (round == _Round.capture)
      return _hop(_square(17), _redYard, (progress - .6) / .4, .55);
    return _square(17);
  }

  bool _warn(int i) =>
      wrong &&
      switch (round) {
        _Round.entry => i >= 20,
        _Round.capture => i >= 20 && i <= 22,
        _Round.safety => i >= 18 && i <= 20,
        _Round.home => i == 57,
      };

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(21),
      color: const Color(0xFF50214B),
      border: Border.all(width: 2.5, color: const Color(0xFFE7AE5C)),
      boxShadow: const [
        BoxShadow(color: Colors.black38, blurRadius: 12, offset: Offset(0, 6)),
      ],
    ),
    child: LayoutBuilder(
      builder: (context, box) {
        final cell = box.maxWidth / 5;
        Widget at(Offset center, double side, Widget child) => Positioned(
          left: (center.dx - side / 2) * cell,
          top: (center.dy - side / 2) * cell,
          width: side * cell,
          height: side * cell,
          child: child,
        );
        final other = _square(
          _home
              ? 56
              : _safe
              ? 17
              : 19,
        );
        return SizedBox(
          height: cell * 4,
          child: AnimatedBuilder(
            animation: motion,
            builder: (context, board) {
              final t = phase == _Phase.done
                  ? 1.0
                  : phase == _Phase.moving
                  ? motion.value
                  : 0.0;
              final compact = _safe ? 1 - .41 * t : 1.0;
              final impact = round == _Round.capture ? (t - .58) / .42 : -1.0;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  board!,
                  if (_home && phase == _Phase.done)
                    at(
                      _square(57).translate(0, -.77),
                      .61,
                      const FittedBox(
                        child: Icon(
                          Icons.emoji_events_rounded,
                          color: goldColor,
                        ),
                      ),
                    ),
                  if (impact >= 0 && impact < 1)
                    at(
                      _square(17),
                      1.55,
                      CustomPaint(painter: _Impact(impact)),
                    ),
                  if (!_home)
                    at(
                      _red(t),
                      _safe ? .64 : compact,
                      const _Pawn(
                        red: true,
                        choosing: false,
                        wrong: false,
                        label: 'Red token',
                      ),
                    ),
                  at(
                    other,
                    1,
                    _Pawn(
                      key: const Key('lesson-other-piece'),
                      choosing: _choose,
                      wrong: wrong,
                      label: _home
                          ? 'Blue token one step from home'
                          : _safe
                          ? 'Blue token on the top row'
                          : 'Blue token on the right',
                      onTap: _choose ? () => onChoice(false) : null,
                    ),
                  ),
                  at(
                    _active(t),
                    compact,
                    _Pawn(
                      key: const Key('lesson-piece'),
                      choosing: _choose,
                      wrong: false,
                      label: switch (round) {
                        _Round.entry => 'Blue token in the yard',
                        _Round.capture => 'Blue token on the star',
                        _Round.safety => 'Blue token on the right',
                        _Round.home => 'Blue token two steps from home',
                      },
                      onTap: _choose ? () => onChoice(true) : null,
                    ),
                  ),
                ],
              );
            },
            child: Stack(
              children: [
                if (_home)
                  const Positioned.fill(child: _HomeLane())
                else
                  for (final red in [false, true])
                    Positioned(
                      left: red ? 2 * cell : 0,
                      top: cell,
                      width: 2 * cell,
                      height: 2 * cell,
                      child: _Yard(red: red),
                    ),
                for (int i = _home ? 53 : 14; i <= (_home ? 57 : 25); i++)
                  at(_square(i), 1, _TrackTile(index: i, warn: _warn(i))),
                if (_home)
                  for (int i = 53; i < 57; i++)
                    at(
                      _square(i).translate(0, .89),
                      .58,
                      Center(
                        child: Text(
                          '${57 - i}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _Pawn extends StatelessWidget {
  final bool red;
  final bool choosing;
  final bool wrong;
  final String label;
  final VoidCallback? onTap;
  const _Pawn({
    super.key,
    this.red = false,
    required this.choosing,
    required this.wrong,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final rim = wrong ? const Color(0xFFFF7531) : goldColor;
    return Semantics(
      label: LudoStringsScope.translate(context, label),
      button: !red,
      enabled: choosing,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (choosing)
              FractionallySizedBox(
                widthFactor: .94,
                heightFactor: .94,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF34124E),
                    border: Border.all(color: rim, width: 2.5),
                    boxShadow: [
                      BoxShadow(color: rim.withAlpha(168), blurRadius: 8),
                    ],
                  ),
                ),
              ),
            FractionallySizedBox(
              widthFactor: .84,
              heightFactor: choosing ? .76 : .83,
              child: Image.asset(
                'assets/images/rush/rush_goti_${red ? 'red' : 'blue'}_mobile_v1.png',
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              ),
            ),
            if (wrong)
              const Align(
                alignment: Alignment.topRight,
                child: CircleAvatar(
                  radius: 10,
                  backgroundColor: Color(0xFFA73F22),
                  foregroundColor: Colors.white,
                  child: Icon(Icons.close_rounded, size: 16),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TrackTile extends StatelessWidget {
  final int index;
  final bool warn;
  const _TrackTile({required this.index, required this.warn});

  @override
  Widget build(BuildContext context) {
    final blue = index == 14 || index >= 53;
    final safe = index == 14 || index == 22;
    final arrow = index >= 53 || index < 18
        ? Icons.chevron_right_rounded
        : index < 21
        ? Icons.keyboard_arrow_down_rounded
        : Icons.chevron_left_rounded;
    return Container(
      margin: const EdgeInsets.all(1.35),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: warn
              ? const [Color(0xFFFFE1AB), Color(0xFFFF9356)]
              : blue
              ? const [Color(0xFF4FBDFF), Color(0xFF2165CA)]
              : const [Color(0xFFFFFCDE), Color(0xFFFFD894)],
        ),
        border: Border.all(
          color: warn ? const Color(0xFFEE5327) : Colors.white60,
          width: 1.5,
        ),
      ),
      child: FittedBox(
        fit: BoxFit.contain,
        child: Padding(
          padding: EdgeInsets.all(safe ? 2 : 4),
          child: Icon(
            index == 57
                ? Icons.flag_rounded
                : safe
                ? Icons.star_rounded
                : arrow,
            color: index == 57 || index == 14
                ? goldColor
                : safe
                ? const Color(0xFFE88D12)
                : warn
                ? const Color(0xFF9A3210)
                : blue
                ? Colors.white70
                : const Color(0xAAAD753E),
            shadows: safe
                ? [
                    const Shadow(
                      color: Colors.black38,
                      offset: Offset(0, 1),
                      blurRadius: 1,
                    ),
                  ]
                : null,
          ),
        ),
      ),
    );
  }
}

class _Yard extends StatelessWidget {
  final bool red;
  const _Yard({required this.red});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.all(2),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Colors.white38, width: 1.5),
      gradient: RadialGradient(
        center: const Alignment(0, -.32),
        radius: .85,
        colors: red
            ? const [Color(0xFFC84949), Color(0xFF6D1D42)]
            : const [Color(0xFF2965C7), Color(0xFF102960)],
      ),
    ),
    child: Stack(
      children: [
        const Align(
          alignment: Alignment(0, -.33),
          child: FractionallySizedBox(
            widthFactor: .60,
            heightFactor: .60,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black26,
                shape: BoxShape.circle,
                border: Border.fromBorderSide(
                  BorderSide(color: Colors.white38, width: 2),
                ),
              ),
            ),
          ),
        ),
        Align(
          alignment: const Alignment(0, .89),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: LocalizedText(
                red ? 'Red yard' : 'Blue yard',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _HomeLane extends StatelessWidget {
  const _HomeLane();
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: const RadialGradient(
        radius: .86,
        colors: [Color(0xFF1768CE), Color(0xFF132C6A)],
      ),
    ),
    child: const Align(
      alignment: Alignment(0, -.68),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.flag_rounded, color: goldColor),
            SizedBox(width: 6),
            LocalizedText(
              'Steps to home',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 18,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Impact extends CustomPainter {
  final double t;
  const _Impact(this.t);
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4 * (1 - t);
    for (int i = 0; i < 10; i++) {
      final ray = Offset.fromDirection(i * math.pi / 5, size.width);
      paint.color = i.isEven ? Colors.white : goldColor;
      canvas.drawLine(
        center + ray * (.24 + t * .17),
        center + ray * (.34 + t * .17),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Impact old) => old.t != t;
}
