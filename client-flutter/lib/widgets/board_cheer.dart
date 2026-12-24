import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../data/table_reactions.dart';
import '../l10n/localized_text.dart';
import '../theme/app_theme.dart';

class CheerButton extends StatelessWidget {
  const CheerButton({
    super.key,
    required this.cheer,
    required this.onTap,
    this.signature = false,
  });
  final TableCheer cheer;
  final VoidCallback onTap;
  final bool signature;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: signature ? 94 : null,
        height: signature ? 57 : 74,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: signature
                ? const [Color(0xFF9C4806), Color(0xFF581946)]
                : const [Color(0xFF662784), Color(0xFF2C0A41)],
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: signature ? goldColor : const Color(0x99FFC167),
            width: 1.5,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                cheer.emoji,
                style: TextStyle(fontSize: signature ? 23 : 29, height: 1.2),
              ),
              const SizedBox(height: 3),
              LocalizedText(
                cheer.label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Reactions belong to the board viewport in both orientations. Nothing in
/// this overlay participates in hit testing, including the sender badge.
class BoardCheer extends StatelessWidget {
  const BoardCheer({
    super.key,
    required this.emoji,
    required this.sender,
    required this.color,
  });
  final String emoji;
  final String sender;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cheer = TableCheer.parse(emoji);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final badge = Align(
      alignment: const Alignment(0, .81),
      child: FractionallySizedBox(
        widthFactor: .61,
        child: Center(
          heightFactor: 1,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 210),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              color: const Color(0xF5210D37),
              border: Border.all(color: color, width: 2),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black45,
                  blurRadius: 8,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 42),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      emoji,
                      style: const TextStyle(fontSize: 24, height: 1.15),
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (cheer != null)
                        LocalizedText(
                          cheer.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: goldColor,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                        ),
                      Text(
                        sender,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return IgnorePointer(
      child: reduced
          ? badge
          : RepaintBoundary(
              child: LayoutBuilder(
                builder: (context, box) {
                  final size = box.biggest;
                  final radius = size.shortestSide * .43;
                  final side = (size.shortestSide * .1).clamp(22.0, 42.0);
                  return TweenAnimationBuilder<double>(
                    duration: const Duration(milliseconds: 2100),
                    tween: Tween(begin: 0, end: 1),
                    child: badge,
                    builder: (context, t, child) {
                      final alpha = math.min(
                        1.0,
                        math.min(t * 12, (1 - t) * 5),
                      );
                      final count = cheer == null ? 4 : 8;
                      return Opacity(
                        opacity: alpha,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            for (var i = 0; i < count; i++)
                              Align(
                                child: Transform.translate(
                                  offset: _orbit(cheer, t, i, count, radius),
                                  child: Transform.rotate(
                                    angle:
                                        math.sin(
                                          t *
                                                  math.pi *
                                                  (cheer == TableCheer.laugh
                                                      ? 14
                                                      : 6) +
                                              i,
                                        ) *
                                        .35,
                                    child: Transform.scale(
                                      scale:
                                          .78 +
                                          .18 * math.sin(8 * math.pi * t + i),
                                      child: ExcludeSemantics(
                                        child: Text(
                                          i.isOdd
                                              ? cheer?.spark ?? '✨'
                                              : (cheer == TableCheer.streak
                                                    ? '🎲'
                                                    : emoji),
                                          style: TextStyle(
                                            fontSize: side,
                                            height: 1,
                                            shadows: const [
                                              Shadow(
                                                color: Colors.black54,
                                                offset: Offset(0, 2),
                                                blurRadius: 4,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            child!,
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
    );
  }

  Offset _orbit(TableCheer? cheer, double t, int i, int count, double r) {
    final phase =
        2 *
        math.pi *
        (i / count + t * (cheer == TableCheer.streak ? .82 : .31));
    final x = math.cos(phase);
    final y = math.sin(phase);
    // A rounded-square orbit keeps the center clear for moving tokens.
    final rim =
        Offset(x.sign * math.sqrt(x.abs()), y.sign * math.sqrt(y.abs())) * r;
    return switch (cheer) {
      TableCheer.knockout =>
        rim * (.46 + .54 * Curves.easeOut.transform((t * 5).clamp(0.0, 1.0))),
      TableCheer.home || TableCheer.celebrate => Offset(
        (i.isEven ? -1 : 1) * r * (.86 + .13 * math.sin(phase * 3)),
        r * (1 - 2 * (((i ~/ 2) / 4 + t * 1.20) % 1)),
      ),
      TableCheer.laugh => rim + Offset(0, .075 * r * math.sin(42 * t + i)),
      TableCheer.tease =>
        Offset(-rim.dx, rim.dy) * (.85 + .12 * math.sin(15 * t + i)),
      TableCheer.congratulate => rim * (.92 + .075 * math.cos(24 * t)),
      _ => rim,
    };
  }
}
