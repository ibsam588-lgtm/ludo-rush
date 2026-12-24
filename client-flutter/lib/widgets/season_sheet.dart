import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import '../models/season_progress.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'profile_avatar.dart';

part 'season_cup.dart';
part 'season_goals.dart';

const _night = Color(0xff180d2f);
const _surface = Color(0xff342050);
const _muted = Color(0xffd2c1e3);
const _lilac = Color(0xffd3acff);
const _mint = Color(0xff70f4c3);
const _gold = Color(0xffffda54);
const _note = TextStyle(
  fontSize: 12,
  height: 1.37,
  color: _muted,
  fontWeight: FontWeight.w500,
);
const _images = 'assets/images/rush/rush_';

TextStyle _bold(double size, [Color color = Colors.white]) => TextStyle(
  fontWeight: FontWeight.w900,
  fontSize: size,
  color: color,
  height: 1.17,
);

Widget _fit(String text, TextStyle style) => FittedBox(
  fit: BoxFit.scaleDown,
  child: LocalizedText(text, style: style, maxLines: 1),
);

Future<void> showSeason(
  BuildContext context,
  AppState state, {
  bool cup = false,
  bool league = false,
}) async {
  final play = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 580),
    backgroundColor: _night,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(27)),
    ),
    builder: (context) => SafeArea(
      top: false,
      child: FractionallySizedBox(
        heightFactor: .93,
        child: DefaultTabController(
          initialIndex: cup
              ? 2
              : league
              ? 1
              : 0,
          length: 3,
          child: ListenableBuilder(
            listenable: state,
            builder: (context, _) {
              final progress = state.season;
              return DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xff471257), _night, Color(0xff190f35)],
                    stops: [0, .43, 1],
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      height: 4,
                      width: 40,
                      margin: const EdgeInsets.only(top: 8),
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        16,
                        0,
                        4,
                        0,
                      ),
                      child: Row(
                        children: [
                          Image.asset(
                            '${_images}game_mascot_mobile_v1.png',
                            width: 28,
                            height: 40,
                            excludeFromSemantics: true,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: _fit(progress.season, _bold(19)),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _Tag(
                            '${progress.stars}',
                            _gold,
                            icon: Icons.star_rounded,
                          ),
                          CloseButton(
                            color: Colors.white,
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 12),
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: const Color(0xff15092c),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: TabBar(
                        labelColor: Colors.white,
                        unselectedLabelColor: _muted,
                        labelStyle: _bold(13),
                        unselectedLabelStyle: _bold(13),
                        indicatorSize: TabBarIndicatorSize.tab,
                        dividerHeight: 0,
                        indicator: BoxDecoration(
                          border: Border.all(color: const Color(0xffc492ee)),
                          borderRadius: BorderRadius.circular(12),
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xff933fcb), Color(0xff54228c)],
                          ),
                        ),
                        labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                        tabs: const [
                          _SeasonTab(Icons.flag_rounded, 'Missions'),
                          _SeasonTab(Icons.shield_rounded, 'Leagues'),
                          _SeasonTab(Icons.emoji_events_rounded, 'Cup'),
                        ],
                      ),
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          _Missions(state),
                          _LeaguePanel(state),
                          _CupPanel(state),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
  if (play == true && context.mounted) await state.startCupRound();
}

class _SeasonTab extends StatelessWidget {
  const _SeasonTab(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 38,
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17),
            const SizedBox(width: 5),
            LocalizedText(text),
          ],
        ),
      ),
    ),
  );
}

class _Page extends StatelessWidget {
  const _Page(this.name, this.children);
  final String name;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ListView(
    key: PageStorageKey('season-$name'),
    padding: const EdgeInsets.fromLTRB(13, 12, 13, 20),
    children: children,
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.tint, {this.icon});
  final String text;
  final Color tint;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: const Color(0xbb120827),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: tint.withAlpha(100)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: tint),
          const SizedBox(width: 3),
        ],
        LocalizedText(
          text,
          style: _bold(icon == Icons.star_rounded ? 15 : 11, tint),
        ),
      ],
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, this.detail);
  final String title, detail;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: _fit(title, _bold(18)),
        ),
      ),
      const SizedBox(width: 10),
      Flexible(
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: _fit(detail, _bold(13, _gold)),
        ),
      ),
    ],
  );
}

class _Showcase extends StatelessWidget {
  const _Showcase({
    required this.child,
    this.color = _gold,
    this.image = 'home_royal_backdrop',
    this.side = false,
  });
  final Widget child;
  final String image;
  final Color color;
  final bool side;
  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    foregroundDecoration: BoxDecoration(
      borderRadius: BorderRadius.circular(21),
      border: Border.all(color: color.withAlpha(190), width: 1.5),
    ),
    decoration: BoxDecoration(
      color: _night,
      borderRadius: BorderRadius.circular(21),

      boxShadow: [BoxShadow(color: color.withAlpha(28), blurRadius: 16)],
    ),
    child: Stack(
      children: [
        Positioned.fill(
          child: Image.asset(
            '$_images${image}_mobile_v1.jpg',
            fit: BoxFit.cover,
            alignment: side ? Alignment.center : Alignment.topCenter,
            excludeFromSemantics: true,
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: side
                  ? const LinearGradient(
                      begin: AlignmentDirectional.centerStart,
                      end: AlignmentDirectional.centerEnd,
                      colors: [
                        Color(0xff230f49),
                        Color(0xef38175e),
                        Color(0x20342145),
                      ],
                      stops: [0, .53, 1],
                    )
                  : const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xd8220d34),
                        Color(0x3306062d),
                        Color(0xcd170623),
                      ],
                      stops: [0, .43, .83],
                    ),
            ),
          ),
        ),
        child,
      ],
    ),
  );
}

class _Prize extends StatelessWidget {
  const _Prize(
    this.image, {
    required this.size,
    required this.accent,
    this.locked = false,
  });
  final String image;
  final double size;
  final Color accent;
  final bool locked;
  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white,
              accent,
              Color.lerp(accent, Colors.black, .43)!,
              accent,
            ],
          ),
          boxShadow: [BoxShadow(color: accent.withAlpha(60), blurRadius: 8)],
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: EdgeInsets.all(size * .044),
              child: ClipOval(
                child: Transform.scale(
                  scale: image == 'victory_parade' ? 1.14 : 1.31,
                  alignment: image == 'victory_parade'
                      ? Alignment.topCenter
                      : Alignment.center,
                  child: Image.asset(
                    '${_images}gift_${image}_mobile_v1.webp',
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                    color: locked ? const Color(0x75423c5d) : null,
                    colorBlendMode: BlendMode.srcATop,
                  ),
                ),
              ),
            ),
            if (locked)
              PositionedDirectional(
                end: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _night,
                    border: Border.all(color: _muted),
                  ),
                  child: const Icon(
                    Icons.lock_rounded,
                    color: Colors.white,
                    size: 12,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
