part of 'results_screen.dart';

String? _quickDecision(GameSnapshot? game) {
  if (game == null ||
      !game.isQuick ||
      game.seats.length != 2 ||
      game.isDraw ||
      game.seats.any((s) => game.forfeitedBy(s.playerId)))
    return null;
  final a = game.quickScore(game.seats.first.seat);
  final b = game.quickScore(game.seats.last.seat);
  final home = (a.home - b.home).abs();
  if (home != 0)
    return home == 1 ? 'Won by 1 token home' : 'Won by $home tokens home';
  final steps = (a.steps - b.steps).abs();
  if (steps == 0) return null;
  return steps == 1
      ? 'Tied on tokens · won by 1 step'
      : 'Tied on tokens · won by $steps steps';
}

class _RewardsRow extends StatelessWidget {
  final AppState state;
  const _RewardsRow({required this.state});

  @override
  Widget build(BuildContext context) {
    final reward =
        state.lastMatchRewards ??
        (state.currentMatchIsBot || state.localMatchActive
            ? const MatchRewards(coins: 0, rating: 0, practice: true)
            : null);
    String delta(int value) => value > 0 ? '+$value' : '$value';
    Widget stat(IconData icon, String label, String value, Color color) {
      return Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              Icon(icon, color: color, size: 21),
              const SizedBox(width: 5),
              Text(
                value,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
              const SizedBox(width: 5),
              LocalizedText(
                label,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      key: const ValueKey('match-reward-receipt'),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: goldColor.withAlpha(60)),
      ),
      child: reward == null
          ? const LocalizedText(
              'Rewards pending',
              style: TextStyle(color: Colors.white70),
            )
          : reward.practice
          ? const LocalizedText(
              'Practice match · no coins or rating changes',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 12),
            )
          : Row(
              children: [
                stat(
                  Icons.monetization_on_rounded,
                  'Coins',
                  delta(reward.coins),
                  goldColor,
                ),
                Container(
                  width: 1,
                  height: 24,
                  color: Colors.white24,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                ),
                stat(
                  Icons.shield_rounded,
                  'Rating',
                  delta(reward.rating),
                  reward.rating < 0
                      ? const Color(0xffff937e)
                      : const Color(0xff77ffbe),
                ),
              ],
            ),
    );
  }
}

class _MatchRecap extends StatelessWidget {
  final AppState state;
  final MatchProgress progress;
  const _MatchRecap({required this.state, required this.progress});

  @override
  Widget build(BuildContext context) {
    final earned = progress.stars;
    final badges = progress.badges;
    final captures = progress.captures;
    if (earned == 0 &&
        badges.isEmpty &&
        progress.advanced.isEmpty &&
        captures == 0) {
      return const SizedBox.shrink();
    }
    const mint = Color(0xff78f4c2);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: const Color(0xff331c50),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xff684689)),
        ),
        child: InkWell(
          key: const ValueKey('match-season-progress'),
          borderRadius: BorderRadius.circular(16),
          onTap: () => showSeason(context, state),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 9, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      earned > 0 ? Icons.star_rounded : Icons.flag_rounded,
                      color: goldColor,
                      size: 23,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: LocalizedText(
                        earned == 0
                            ? 'Mission progress'
                            : earned == 1
                            ? '+1 season star'
                            : '+$earned season stars',
                        style: const TextStyle(
                          color: goldColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (captures > 0)
                      LocalizedText(
                        captures == 1 ? '1 capture' : '$captures captures',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white70,
                      size: 21,
                    ),
                  ],
                ),
                for (final m in progress.advanced)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: LocalizedText(
                            m.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (m.count == m.goal)
                          const Icon(
                            Icons.check_circle_rounded,
                            color: mint,
                            size: 18,
                          )
                        else
                          Text(
                            '${m.count}/${m.goal}',
                            style: const TextStyle(
                              color: mint,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                      ],
                    ),
                  ),
                if (badges.isNotEmpty) ...[
                  const Divider(color: Colors.white24, height: 17),
                  Wrap(
                    spacing: 8,
                    runSpacing: 5,
                    children: [
                      for (final name in badges)
                        Semantics(
                          label: 'Badge unlocked',
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.workspace_premium_rounded,
                                size: 17,
                                color: goldColor,
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: LocalizedText(
                                  name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultActions extends StatelessWidget {
  final AppState state;
  final String winnerName, mode;
  final bool won;

  const _ResultActions({
    required this.state,
    required this.won,
    required this.winnerName,
    required this.mode,
  });

  Future<void> _share(BuildContext context) async {
    SoundService.tap();
    final game = state.lastSnapshot;
    final result = game?.isDraw == true
        ? 'We tied in Quick Ludo!'
        : won && game?.isTeam != true
        ? 'I won a Ludo Cheer match!'
        : '$winnerName won our Ludo Cheer match.';
    final shared = await AppPlatformService.shareText(
      '$result Play Ludo Cheer: ${AppPlatformService.storeListing}',
    );
    if (!context.mounted || shared) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: LocalizedText(
            'Result copied. Paste it into any app to share.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final cup = state.isCupMatch;
    final rematch =
        !cup && !state.isSpectator && state.lastSnapshot?.status == 'finished';
    final again = won ? 'Play Again' : 'Try Again';
    void play() {
      final offline = state.currentMatchIsBot;
      Navigator.of(context).popUntil((r) => r.isFirst);
      if (offline) {
        state.startOfflineMatch(mode);
      } else {
        state.startQuickMatch(mode);
      }
    }

    Widget action(String label, VoidCallback tap, {bool primary = false}) =>
        Expanded(
          child: FilledButton(
            onPressed: tap,
            style: FilledButton.styleFrom(
              backgroundColor: primary ? goldColor : const Color(0xff452963),
              foregroundColor: primary ? const Color(0xff351837) : Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 49),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: LocalizedText(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        );

    return ColoredBox(
      color: const Color(0xff190e2c),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        action(
                          'Back to Lobby',
                          () => Navigator.of(
                            context,
                          ).pushNamedAndRemoveUntil('/home', (_) => false),
                        ),
                        const SizedBox(width: 10),
                        if (cup)
                          action(
                            'Cup bracket',
                            () => showSeason(context, state, cup: true),
                            primary: true,
                          )
                        else if (rematch)
                          action(
                            'Rematch',
                            () => state.tables.rematch(context),
                            primary: true,
                          )
                        else
                          action(again, play, primary: true),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Flexible(
                          child: TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xffe6d2ff),
                            ),
                            onPressed: () => _share(context),
                            icon: const Icon(Icons.ios_share_rounded, size: 16),
                            label: LocalizedText(
                              'Share Result',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                        if (rematch)
                          Flexible(
                            child: TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xffe6d2ff),
                              ),
                              onPressed: play,
                              icon: Icon(
                                state.currentMatchIsBot
                                    ? Icons.tune_rounded
                                    : Icons.shuffle_rounded,
                                size: 19,
                              ),
                              label: LocalizedText(
                                again,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            ListenableBuilder(
              listenable: LevelPlayAdService.instance,
              builder: (context, _) => LevelPlayAdService.instance.canShowBanner
                  ? const LevelPlayBannerAd(placementName: 'ResultsBanner')
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}
