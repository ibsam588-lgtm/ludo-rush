part of 'season_sheet.dart';

const _badges = [
  ('victory_parade', _gold),
  ('lucky_dice', Color(0xffff9866)),
  ('coin_ship', Color(0xff71dcff)),
  ('friendship_heart', Color(0xffff83c0)),
  ('mascot_cheer', _mint),
  ('firework_castle', _lilac),
  ('royal_crown', _gold),
];

class _Missions extends StatelessWidget {
  const _Missions(this.state);
  final AppState state;
  @override
  Widget build(BuildContext context) {
    final s = state.season;
    final badges = s.badges(state.wins);
    final earned = badges.where((b) => b.unlocked).length;
    final missions = s.missions;
    return _Page('missions', [
      _Showcase(
        side: true,
        image: 'club_rewards_banner',
        color: _lilac,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: FractionallySizedBox(
            widthFactor: .63,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _fit('Daily missions', _bold(22)),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    children: [
                      for (int i = 0; i < missions.length; i++)
                        Icon(
                          i < s.completed
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          size: 27,
                          color: i < s.completed ? _gold : Colors.white70,
                        ),
                      const SizedBox(width: 7),
                      Text(
                        '${s.completed} / ${missions.length}',
                        style: _bold(15, _gold),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                const LocalizedText('Resets at 00:00 UTC', style: _note),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      const LocalizedText(
        'Earn a star for each goal. Solo and online games count.',
        style: _note,
      ),
      const SizedBox(height: 10),
      for (int i = 0; i < missions.length; i++) _Goal(missions[i], i),
      const SizedBox(height: 8),
      _Heading('Profile badges', '$earned / ${badges.length}'),
      const SizedBox(height: 12),
      LayoutBuilder(
        builder: (context, box) {
          final cols = box.maxWidth >= 470
              ? 4
              : box.maxWidth >= 320
              ? 3
              : 2;
          return Wrap(
            spacing: 8,
            runSpacing: 13,
            children: [
              for (int i = 0; i < badges.length; i++)
                SizedBox(
                  width: (box.maxWidth - 8 * (cols - 1)) / cols,
                  child: _Badge(badges[i], i),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 18),
      const LocalizedText(
        'Mission stars and badges are saved on this device.',
        style: _note,
      ),
    ]);
  }
}

class _Goal extends StatelessWidget {
  const _Goal(this.mission, this.index);
  final Mission mission;
  final int index;

  @override
  Widget build(BuildContext context) {
    final complete = mission.count == mission.goal;
    final color = complete
        ? _mint
        : const [Color(0xffff847e), _gold, Color(0xff73d7ff)][index];
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.fromLTRB(8, 10, 11, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: color.withAlpha(complete ? 170 : 84)),
        gradient: LinearGradient(
          colors: [Color.alphaBlend(color.withAlpha(46), _surface), _surface],
          stops: const [0, .55],
        ),
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 48,
            child: switch (index) {
              0 => Stack(
                children: [
                  Positioned(
                    left: 5,
                    top: 4,
                    child: Transform.rotate(
                      angle: -.33,
                      child: _pawn('red', 36),
                    ),
                  ),
                  Positioned(
                    right: 1,
                    bottom: 0,
                    child: Transform.rotate(
                      angle: .25,
                      child: _pawn('blue', 31),
                    ),
                  ),
                  const Positioned(
                    right: 2,
                    top: 0,
                    child: Icon(Icons.bolt_rounded, color: _gold, size: 19),
                  ),
                ],
              ),
              1 => const _Prize('victory_parade', size: 44, accent: _gold),
              _ => Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(top: 0, left: 6, child: _pawn('blue', 27)),
                  Positioned(top: 0, right: 6, child: _pawn('green', 27)),
                  Positioned(bottom: 0, left: 0, child: _pawn('red', 31)),
                  Positioned(bottom: 0, right: 0, child: _pawn('yellow', 31)),
                ],
              ),
            },
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LocalizedText(mission.title, style: _bold(14)),
                const SizedBox(height: 8),
                _Meter(mission.count / mission.goal, color),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            children: [
              Icon(
                complete ? Icons.star_rounded : Icons.star_outline_rounded,
                color: complete ? _gold : _muted,
                size: 22,
              ),
              Text(
                '${mission.count} / ${mission.goal}',
                style: _bold(12, color),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pawn(String name, double size) => Image.asset(
    '${_images}goti_${name}_mobile_v1.png',
    height: size,
    excludeFromSemantics: true,
  );
}

class _Meter extends StatelessWidget {
  const _Meter(this.progress, this.tint);
  final double progress;
  final Color tint;

  @override
  Widget build(BuildContext context) => Semantics(
    value: '${(progress * 100).round()}%',
    child: Container(
      height: 9,
      width: double.infinity,
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        color: const Color(0xff160e2c),
        borderRadius: BorderRadius.circular(8),
      ),
      child: FractionallySizedBox(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: progress.clamp(0.0, 1.0),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color.lerp(tint, Colors.white, .56)!, tint],
            ),
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
    ),
  );
}

class _Badge extends StatelessWidget {
  const _Badge(this.badge, this.index);
  final BadgeMilestone badge;
  final int index;
  @override
  Widget build(BuildContext context) {
    final (image, color) = _badges[index];
    return Semantics(
      label: badge.unlocked ? 'Unlocked' : 'Locked',
      child: Column(
        children: [
          _Prize(
            image,
            size: 58,
            accent: badge.unlocked ? color : const Color(0xff9487a8),
            locked: !badge.unlocked,
          ),
          const SizedBox(height: 6),
          LocalizedText(
            badge.name,
            textAlign: TextAlign.center,
            style: _bold(13, badge.unlocked ? color : Colors.white),
          ),
          const SizedBox(height: 2),
          LocalizedText(
            badge.need,
            textAlign: TextAlign.center,
            style: _note.copyWith(fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class ProfileBadges extends StatelessWidget {
  const ProfileBadges(this.state, {super.key});
  final AppState state;
  @override
  Widget build(BuildContext context) {
    final earned = state.season.badges(state.wins).where((b) => b.unlocked);
    return Material(
      color: _surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => showSeason(context, state),
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Row(
            children: [
              _Shield(state.league, 40),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LocalizedText(
                      '${state.league.title}  •  ${earned.length} badges',
                      style: _bold(15, _gold),
                    ),
                    const SizedBox(height: 3),
                    if (earned.isEmpty)
                      const LocalizedText(
                        'View missions and badges',
                        style: _note,
                      )
                    else
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final b in earned)
                            LocalizedText(b.name, style: _note),
                        ],
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: _muted),
            ],
          ),
        ),
      ),
    );
  }
}

const _metals = [
  Color(0xffff9c60),
  Color(0xffd2e5ff),
  _gold,
  Color(0xff70f1ff),
  Color(0xffff9cff),
];

class _LeaguePanel extends StatelessWidget {
  const _LeaguePanel(this.state);
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final current = state.league, next = current.next;
    final tint = _metals[current.index];
    final players = [
      for (final p in state.friends)
        (name: p.displayName, rating: p.rating, me: false),
      (name: 'You', rating: state.rating, me: true),
    ]..sort((a, b) => b.rating.compareTo(a.rating));
    return _Page('leagues', [
      _Showcase(
        color: tint,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Row(
                children: [
                  _Shield(current, 82),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fit(current.title, _bold(25, tint)),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(
                              Icons.emoji_events_rounded,
                              size: 19,
                              color: _gold,
                            ),
                            const SizedBox(width: 5),
                            Text('${state.rating}', style: _bold(19)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LocalizedText(
                          next == null
                              ? 'You reached the top league. Keep playing to defend your rating.'
                              : '${next.minimum - state.rating} points to ${next.title}',
                          style: _bold(13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (next != null) ...[
                const SizedBox(height: 13),
                _Meter(
                  (state.rating - current.minimum) /
                      (next.minimum - current.minimum),
                  tint,
                ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      const LocalizedText(
        'Online wins earn 12 points and losses cost 6. Practice keeps your rating unchanged.',
        style: _note,
      ),
      const SizedBox(height: 14),
      for (final tier in RankedLeague.values.reversed)
        _Tier(
          tier,
          selected: tier == current,
          reached: tier.index <= current.index,
        ),
      if (players.length > 1) ...[
        const SizedBox(height: 14),
        _Heading('Friend standings', '${players.length}'),
        const SizedBox(height: 8),
        for (final (rank, p) in players.indexed)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: Text('#${rank + 1}', style: _bold(16, _muted)),
            title: LocalizedText(
              p.name,
              style: _bold(14, p.me ? _gold : Colors.white),
            ),
            subtitle: LocalizedText(
              RankedLeague.forRating(p.rating).title,
              style: _note,
            ),
            trailing: Text('${p.rating}', style: _bold(16, _gold)),
          ),
      ],
    ]);
  }
}

class _Tier extends StatelessWidget {
  const _Tier(this.tier, {required this.selected, required this.reached});
  final RankedLeague tier;
  final bool selected, reached;

  @override
  Widget build(BuildContext context) {
    final color = _metals[tier.index];
    return Container(
      key: ValueKey('tier-${tier.name}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        gradient: LinearGradient(
          colors: [
            Color.alphaBlend(color.withAlpha(selected ? 85 : 32), _surface),
            _surface,
          ],
        ),
        border: Border.all(
          color: selected ? color : Colors.white12,
          width: selected ? 1.6 : 1,
        ),
      ),
      child: Row(
        children: [
          _Shield(tier, 42),
          const SizedBox(width: 11),
          Expanded(child: LocalizedText(tier.title, style: _bold(16, color))),
          if (selected) const _Tag('You', _mint),
          if (!reached)
            const Icon(Icons.lock_outline_rounded, color: _muted, size: 15),
          const SizedBox(width: 7),
          Text('${tier.minimum}+', style: _bold(14)),
        ],
      ),
    );
  }
}

class _Shield extends StatelessWidget {
  const _Shield(this.tier, this.size);
  final RankedLeague tier;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _Enamel(tier),
      child: Center(
        child: Padding(
          padding: EdgeInsets.only(bottom: size * .05),
          child: Icon(
            const [
              Icons.star_rounded,
              Icons.bolt_rounded,
              Icons.military_tech_rounded,
              Icons.diamond_rounded,
              Icons.emoji_events_rounded,
            ][tier.index],
            size: size * .45,
            color: _metals[tier.index],
            shadows: const [
              Shadow(color: Colors.black54, offset: Offset(0, 2)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Enamel extends CustomPainter {
  const _Enamel(this.tier);
  final RankedLeague tier;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final metal = _metals[tier.index];
    final dark = Color.lerp(metal, Colors.black, .53)!;
    final shape = Path()
      ..moveTo(50, 3)
      ..quadraticBezierTo(75, 15, 92, 16)
      ..cubicTo(90, 65, 84, 74, 50, 97)
      ..cubicTo(16, 74, 10, 65, 8, 16)
      ..quadraticBezierTo(25, 15, 50, 3)
      ..close();
    const rect = Rect.fromLTWH(0, 0, 100, 100);
    canvas.drawPath(shape.shift(const Offset(0, 3)), Paint()..color = dark);
    canvas.drawPath(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [metal, Colors.white, metal, dark, metal, Colors.white],
          stops: const [0, .25, .39, .64, .79, 1],
        ).createShader(rect),
    );
    canvas.translate(50, 50);
    canvas.scale(.79);
    canvas.translate(-50, -50);
    canvas.drawPath(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(metal, _night, .36)!,
            Color.lerp(metal, _night, .67)!,
            _night,
          ],
        ).createShader(rect),
    );
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = dark
        ..strokeWidth = 3,
    );
    canvas.clipPath(shape);
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(100, 0)
        ..lineTo(100, 20)
        ..lineTo(0, 71)
        ..close(),
      Paint()..color = Colors.white12,
    );
  }

  @override
  bool shouldRepaint(_Enamel old) => tier != old.tier;
}
