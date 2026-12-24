import 'package:flutter/material.dart';

import '../models/season_progress.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../l10n/localized_text.dart';

const _surface = Color(0xff351958);
const _muted = Color(0xffd3c6ec);
const _mint = Color(0xff71f3c3);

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
    backgroundColor: const Color(0xff200e38),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (context) => SafeArea(
      top: false,
      child: FractionallySizedBox(
        heightFactor: .88,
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
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 4, 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: LocalizedText(
                            progress.season,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 19,
                            ),
                          ),
                        ),
                        const Icon(Icons.star_rounded, color: goldColor),
                        Text(
                          ' ${progress.stars}',
                          style: const TextStyle(
                            color: goldColor,
                            fontWeight: FontWeight.w900,
                            fontSize: 18,
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const TabBar(
                    labelColor: goldColor,
                    unselectedLabelColor: _muted,
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicatorColor: goldColor,
                    labelPadding: EdgeInsets.symmetric(horizontal: 4),
                    tabs: [
                      Tab(child: LocalizedText('Missions')),
                      Tab(child: LocalizedText('Leagues')),
                      Tab(child: LocalizedText('Cup')),
                    ],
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
              );
            },
          ),
        ),
      ),
    ),
  );
  if (play == true && context.mounted) await state.startCupRound();
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.subtitle, this.children);
  final String title, subtitle;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      LocalizedText(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 22,
          fontWeight: FontWeight.w900,
        ),
      ),
      const SizedBox(height: 5),
      LocalizedText(
        subtitle,
        style: const TextStyle(color: _muted, fontSize: 13),
      ),
      const SizedBox(height: 16),
      ...children,
    ],
  );
}

class _Card extends StatelessWidget {
  const _Card(this.child, {this.selected = false});
  final bool selected;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 9),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: selected ? const Color(0xff4c285c) : _surface,
      border: Border.all(color: selected ? goldColor : Colors.white12),
      borderRadius: BorderRadius.circular(15),
    ),
    child: child,
  );
}

class _Missions extends StatelessWidget {
  const _Missions(this.state);
  final AppState state;
  @override
  Widget build(BuildContext context) {
    final s = state.season;
    return _Section(
      'Daily missions',
      'Earn a star for each goal. Solo and online games count. Resets at 00:00 UTC.',
      [
        for (final m in s.missions)
          _Card(
            Column(
              children: [
                Row(
                  children: [
                    Icon(
                      m.count == m.goal
                          ? Icons.stars_rounded
                          : Icons.star_border_rounded,
                      color: m.count == m.goal ? goldColor : _muted,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: LocalizedText(
                        m.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Text(
                      '  ${m.count} / ${m.goal}',
                      style: const TextStyle(
                        color: _mint,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                LinearProgressIndicator(
                  value: m.count / m.goal,
                  color: _mint,
                  backgroundColor: Colors.white12,
                  borderRadius: BorderRadius.circular(4),
                  minHeight: 6,
                ),
              ],
            ),
            selected: m.count == m.goal,
          ),
        const SizedBox(height: 10),
        const LocalizedText(
          'Profile badges',
          style: TextStyle(
            color: goldColor,
            fontWeight: FontWeight.w900,
            fontSize: 18,
          ),
        ),
        const SizedBox(height: 10),
        for (final badge in s.badges(state.wins))
          _Card(
            Row(
              children: [
                Icon(
                  badge.unlocked
                      ? Icons.workspace_premium_rounded
                      : Icons.lock_outline_rounded,
                  color: badge.unlocked ? goldColor : _muted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LocalizedText(
                        badge.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      LocalizedText(
                        badge.need,
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const LocalizedText(
          'Mission stars and badges are saved on this device.',
          style: TextStyle(color: _muted),
        ),
      ],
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
      color: const Color(0xff301043),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => showSeason(context, state),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const Icon(Icons.workspace_premium_rounded, color: goldColor),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LocalizedText(
                      '${state.league.title}  •  ${earned.length} badges',
                      style: const TextStyle(
                        color: goldColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (earned.isEmpty)
                      const LocalizedText(
                        'View missions and badges',
                        style: TextStyle(color: _muted, fontSize: 12),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final b in earned)
                            LocalizedText(
                              b.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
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

class _LeaguePanel extends StatelessWidget {
  const _LeaguePanel(this.state);
  final AppState state;
  @override
  Widget build(BuildContext context) {
    final current = state.league, next = current.next;
    final players = [
      for (final p in state.friends) MapEntry(p.displayName, p.rating),
      MapEntry('You', state.rating),
    ]..sort((a, b) => b.value.compareTo(a.value));
    return _Section(
      '${current.title}  •  ${state.rating}',
      next == null
          ? 'You reached the top league. Keep playing to defend your rating.'
          : '${next.minimum - state.rating} points to ${next.title}. Online wins earn 12 points and losses cost 6. Practice keeps your rating unchanged.',
      [
        if (next != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: LinearProgressIndicator(
              color: goldColor,
              backgroundColor: Colors.white12,
              minHeight: 7,
              value:
                  (state.rating - current.minimum) /
                  (next.minimum - current.minimum),
            ),
          ),
        for (final tier in RankedLeague.values.toList().reversed)
          _Card(
            Row(
              children: [
                Icon(
                  Icons.shield_rounded,
                  color: const [
                    Color(0xffef935d),
                    Color(0xffc6cee3),
                    goldColor,
                    Color(0xff65f9ff),
                    Color(0xfff794ff),
                  ][tier.index],
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: LocalizedText(
                    tier.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text('${tier.minimum}+', style: const TextStyle(color: _muted)),
              ],
            ),
            selected: tier == current,
          ),
        if (players.length > 1) ...[
          const SizedBox(height: 12),
          const LocalizedText(
            'Friend standings',
            style: TextStyle(
              color: goldColor,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
          for (final p in players)
            ListTile(
              title: LocalizedText(
                p.key,
                style: const TextStyle(color: Colors.white),
              ),
              subtitle: LocalizedText(
                RankedLeague.forRating(p.value).title,
                style: const TextStyle(color: _muted),
              ),
              trailing: Text(
                '${p.value}',
                style: const TextStyle(color: goldColor),
              ),
            ),
        ],
      ],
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
    return _Section(
      'Season cup  •  $title',
      'Beat three of seven bots offline. The other matches are simulated. Ends ${s.endDate} UTC.',
      [
        _Card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LocalizedText(
                s.cupOver
                    ? 'Winner  •  ${stages.last.first}'
                    : '${s.opponent}  •  ${s.cupLevel.toUpperCase()}',
                style: const TextStyle(
                  color: goldColor,
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 6),
              LocalizedText(
                s.cupOver
                    ? 'Lifetime cups won  ${s.cups}'
                    : 'Classic Ludo. Win to advance. Resigning ends your run.',
                style: const TextStyle(color: _muted, fontSize: 13),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: s.cupOver
                    ? state.restartCup
                    : () => Navigator.pop(context, true),
                style: FilledButton.styleFrom(
                  backgroundColor: goldColor,
                  foregroundColor: bgDeep,
                  minimumSize: const Size(0, 48),
                ),
                icon: Icon(
                  s.cupOver ? Icons.refresh_rounded : Icons.play_arrow_rounded,
                ),
                label: LocalizedText(
                  s.cupOver
                      ? 'Draw new bracket'
                      : 'Play ${SeasonProgress.rounds[s.round].toLowerCase()}',
                ),
              ),
            ],
          ),
          selected: true,
        ),
        for (int r = 0; r < 3; r++) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: LocalizedText(
              SeasonProgress.rounds[r],
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          _Card(
            Column(
              children: [
                for (int i = 0; i < stages[r].length; i += 2)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        for (int k = 0; k < 2; k++) ...[
                          if (k == 1)
                            const Text(
                              ' vs ',
                              style: TextStyle(color: _muted, fontSize: 11),
                            ),
                          Expanded(
                            child: LocalizedText(
                              stages[r][i + k].isEmpty
                                  ? 'TBD'
                                  : stages[r][i + k],
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color:
                                    stages[r + 1][i ~/ 2].isNotEmpty &&
                                        stages[r][i + k] ==
                                            stages[r + 1][i ~/ 2]
                                    ? _mint
                                    : stages[r][i + k] == 'You'
                                    ? goldColor
                                    : Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
