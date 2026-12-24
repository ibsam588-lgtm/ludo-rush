part of 'season_sheet.dart';

// Each opponent keeps the same portrait as they advance, even after reopening.
const _portraits = {
  'Bot Nova': 8,
  'Bot Jade': 10,
  'Bot Leo': 5,
  'Bot Mika': 4,
  'Bot Pip': 6,
  'Bot Zoya': 7,
  'Bot Ash': 11,
};

class _Portrait extends StatelessWidget {
  const _Portrait(this.state, this.name, this.size, this.tint);
  final AppState state;
  final String name;
  final double size;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final you = name == 'You';
    final preset = _portraits[name];
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size > 30 ? 3 : 1),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, tint, Color.lerp(tint, Colors.black, .36)!],
          ),
          boxShadow: [
            if (size > 30)
              BoxShadow(color: tint.withAlpha(122), blurRadius: 18),
            const BoxShadow(color: Colors.black54, offset: Offset(0, 2)),
          ],
        ),
        child: FittedBox(
          child: SizedBox.square(
            dimension: 72,
            child: ProfileAvatarView(
              preset: you
                  ? state.avatarPreset
                  : preset == state.avatarPreset
                  ? 9
                  : preset ?? 4,
              imagePath: you ? state.avatarImagePath : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _CupPanel extends StatelessWidget {
  const _CupPanel(this.state);
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final s = state.season;
    final stages = s.bracket('You');
    final title = s.eliminated
        ? 'Knocked out'
        : s.cupOver
        ? 'Cup champion!'
        : SeasonProgress.rounds[s.round];
    final tint = s.eliminated ? _lilac : _gold;
    final compact = MediaQuery.sizeOf(context).height < 680;
    Widget player(String name, Color color) => Expanded(
      child: Column(
        children: [
          TweenAnimationBuilder<double>(
            key: ValueKey(name),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 460),
            tween: Tween(begin: .82, end: 1),
            curve: Curves.easeOutBack,
            child: _Portrait(state, name, compact ? 56 : 72, color),
            builder: (_, scale, portrait) =>
                Transform.scale(scale: scale, child: portrait),
          ),
          const SizedBox(height: 6),
          _fit(name, _bold(16, color)),
        ],
      ),
    );
    return _Page('cup', [
      _Showcase(
        color: tint,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: _fit('Season cup  •  $title', _bold(17)),
                    ),
                  ),
                  const SizedBox(width: 7),
                  if (!s.cupOver)
                    _Tag(
                      s.cupLevel.toUpperCase(),
                      const Color(0xffffd7a4),
                      icon: Icons.local_fire_department_rounded,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (!s.cupOver)
                Row(
                  children: [
                    player('You', _gold),
                    Transform.rotate(
                      angle: -.12,
                      child: Text(
                        'VS',
                        style: _bold(compact ? 27 : 37, _gold).copyWith(
                          fontStyle: FontStyle.italic,
                          letterSpacing: -2,
                          shadows: const [
                            Shadow(
                              color: Color(0xffc04823),
                              offset: Offset(0, 3),
                            ),
                            Shadow(color: Color(0xff390521), blurRadius: 7),
                          ],
                        ),
                      ),
                    ),
                    player(stages[s.round][1], const Color(0xffa9edff)),
                  ],
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: Center(
                        child: _Portrait(
                          state,
                          stages.last.single,
                          compact ? 56 : 72,
                          _gold,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Column(
                        children: [
                          _fit(
                            'Winner  •  ${stages.last.single}',
                            _bold(19, _gold),
                          ),
                          const SizedBox(height: 6),
                          _fit('Lifetime cups won  ${s.cups}', _bold(14)),
                        ],
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 10),
              _CupButton(
                key: ValueKey('cup-${s.attempts}-${s.round}-${s.cupOver}'),
                label: s.cupOver
                    ? 'Draw new bracket'
                    : 'Play ${SeasonProgress.rounds[s.round].toLowerCase()}',
                restart: s.cupOver,
                onTap: s.cupOver
                    ? state.restartCup
                    : () => Navigator.pop(context, true),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      _Heading('Cup bracket', '${s.round} / 3 wins'),
      const SizedBox(height: 10),
      _Bracket(state, stages),
      const SizedBox(height: 8),
      if (!s.cupOver)
        const LocalizedText(
          'Classic Ludo. Win to advance. Resigning ends your run.',
          style: _note,
        ),
      const SizedBox(height: 5),
      LocalizedText(
        'Beat three of seven bots offline. The other matches are simulated. Ends ${s.endDate} UTC.',
        style: _note,
      ),
    ]);
  }
}

class _CupButton extends StatelessWidget {
  const _CupButton({
    super.key,
    required this.label,
    required this.restart,
    required this.onTap,
  });
  final String label;
  final bool restart;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(15),
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xfffff29e), Color(0xffffcf30), Color(0xffffad13)],
      ),
      border: Border.all(color: const Color(0xffffeca1), width: 1.5),
      boxShadow: const [
        BoxShadow(color: Color(0xffa9400b), offset: Offset(0, 3)),
      ],
    ),
    child: TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: bgDeep,
        minimumSize: const Size.fromHeight(46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              restart ? Icons.refresh_rounded : Icons.play_arrow_rounded,
              size: 25,
            ),
            const SizedBox(width: 5),
            LocalizedText(label, style: _bold(17, bgDeep)),
          ],
        ),
      ),
    ),
  );
}

// A fixed three-column tree keeps every participant visible on phones. The
// connectors use the same vertical centers as the paired match tiles.
class _Bracket extends StatelessWidget {
  const _Bracket(this.state, this.stages);
  final AppState state;
  final List<List<String>> stages;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final s = state.season;
      final gap = box.maxWidth < 330 ? 11.0 : 15.0;
      final width = (box.maxWidth - gap * 2) / 3;
      final height = (box.maxWidth * .78).clamp(248.0, 316.0);
      final slot = height / 4 - 7;
      final small = width < 102;
      final border = BorderRadius.circular(10);

      Widget duel(int r, int i) {
        final winner = stages[r + 1][i];
        final active = !s.cupOver && r == s.round && i == 0;
        final completed = winner.isNotEmpty;
        final highlight = active
            ? _gold
            : winner == 'You'
            ? _mint
            : Colors.white24;
        Widget row(String name) {
          final won = completed && name == winner;
          final me = name == 'You';
          final tone = won
              ? _mint
              : completed
              ? _muted
              : me
              ? _gold
              : Colors.white;
          return Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: small ? 4 : 6,
                vertical: 2,
              ),
              child: Row(
                children: [
                  if (name.isEmpty) ...[
                    Icon(
                      Icons.lock_outline_rounded,
                      color: _muted.withAlpha(148),
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Expanded(child: _fit('TBD', _bold(11, _muted))),
                  ] else ...[
                    _Portrait(
                      state,
                      name,
                      small ? 16 : 20,
                      me ? _gold : _lilac,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: _fit(name, _bold(12, tone)),
                      ),
                    ),
                    if (won)
                      const Icon(Icons.check_rounded, size: 13, color: _mint),
                  ],
                ],
              ),
            ),
          );
        }

        return Container(
          key: ValueKey('duel-$r-$i'),
          height: slot,
          width: width,
          decoration: BoxDecoration(
            borderRadius: border,
            border: Border.all(color: highlight, width: active ? 1.7 : 1),
            color: active
                ? const Color(0xff653052)
                : stages[r][2 * i].isEmpty
                ? const Color(0xff211739)
                : _surface,
            boxShadow: [
              if (active) BoxShadow(color: _gold.withAlpha(60), blurRadius: 12),
            ],
          ),
          child: Column(
            children: [
              row(stages[r][2 * i]),
              const Divider(height: 1, color: Colors.white12),
              row(stages[r][2 * i + 1]),
            ],
          ),
        );
      }

      return Column(
        children: [
          Row(
            textDirection: TextDirection.ltr,
            children: [
              for (int r = 0; r < 3; r++) ...[
                if (r > 0) SizedBox(width: gap),
                SizedBox(
                  width: width,
                  child: _fit(
                    SeasonProgress.rounds[r],
                    _bold(
                      13,
                      r < s.round
                          ? _mint
                          : r == s.round && !s.cupOver
                          ? _gold
                          : _muted,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: height,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: CustomPaint(
                painter: _Links(gap, s.round, s.cupOver),
                child: Stack(
                  children: [
                    for (int r = 0; r < 3; r++)
                      for (int i = 0; i < stages[r].length ~/ 2; i++)
                        Positioned(
                          left: r * (width + gap),
                          top: (i + .5) * height / (4 >> r) - slot / 2,
                          child: duel(r, i),
                        ),
                    Positioned(
                      left: 2 * (width + gap),
                      top: 6,
                      width: width,
                      height: height * .31,
                      child: _Prize(
                        'victory_parade',
                        size: width * .72,
                        accent: _gold,
                      ),
                    ),
                    if (s.cupOver)
                      Positioned(
                        left: 2 * (width + gap),
                        bottom: height * .11,
                        width: width,
                        child: Column(
                          children: [
                            const Icon(
                              Icons.emoji_events_rounded,
                              color: _gold,
                              size: 24,
                            ),
                            _fit(stages.last.single, _bold(13, _gold)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _Links extends CustomPainter {
  const _Links(this.gap, this.round, this.over);
  final double gap;
  final int round;
  final bool over;
  @override
  void paint(Canvas canvas, Size size) {
    final col = (size.width - 2 * gap) / 3;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (int r = 0; r < 2; r++) {
      final x = col + r * (col + gap);
      final step = size.height / (4 >> r);
      for (int i = 0; i < (2 >> r); i++) {
        final y = step * (2 * i + 1);
        pen.color = r < round || over
            ? _mint.withAlpha(142)
            : const Color(0xff84698d);
        canvas.drawPath(
          Path()
            ..moveTo(x, y - step / 2)
            ..relativeLineTo(gap / 2, 0)
            ..relativeLineTo(0, step)
            ..relativeLineTo(-gap / 2, 0),
          pen,
        );
        canvas.drawLine(Offset(x + gap / 2, y), Offset(x + gap, y), pen);
        if (i == 0 && r < round) {
          pen.color = _gold;
          canvas.drawPath(
            Path()
              ..moveTo(x, y - step / 2)
              ..relativeLineTo(gap / 2, 0)
              ..relativeLineTo(0, step / 2)
              ..relativeLineTo(gap / 2, 0),
            pen,
          );
        }
      }
    }
    pen.color = over ? _gold : const Color(0xff84698d);
    canvas.drawLine(
      Offset(size.width - col / 2, size.height * .32),
      Offset(size.width - col / 2, size.height * .385),
      pen,
    );
  }

  @override
  bool shouldRepaint(_Links old) =>
      gap != old.gap || round != old.round || over != old.over;
}
