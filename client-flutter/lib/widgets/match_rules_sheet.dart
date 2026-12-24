import 'package:flutter/material.dart';
import '../data/economy.dart';
import '../l10n/localized_text.dart';
import '../models/game_snapshot.dart';

List<String> rulesForMode(String mode) => mode == 'snakes_ladders'
    ? const [
        'Start on square 1. Tap the dice; your token moves automatically after the roll.',
        'Land at a ladder’s foot to climb; a snake’s head sends you down.',
        'Reach square 100 with an exact roll to win. An overshoot passes your turn.',
        'A six moves you six squares. There is no extra roll in Snakes & Ladders.',
      ]
    : [
        if (mode == GameSnapshot.quickMode) ...[
          'Race two tokens home in 5 minutes. Each turn lasts 15 seconds. Finish both tokens first to win immediately.',
          'At the buzzer, whoever has more tokens home wins. If tied, compare total steps, counting one to leave the yard. Equal scores are a draw.',
        ],
        if (mode == GameSnapshot.teamMode) ...[
          'Opposite players are teammates. Red and Yellow face Blue and Green. You cannot capture a teammate.',
          'Once all four of your tokens are home, move your partner’s tokens on your turns. Get all eight home for a shared win.',
        ],
        'Roll a six to bring a token out of the yard. Tap a highlighted token to move.',
        'A six or a capture earns another roll. If no token can move, your turn passes.',
        'Capture an opposing token to send it back to the yard. Star squares are safe. Stacked tokens do not block movement.',
        if (mode == GameSnapshot.teamMode || mode == GameSnapshot.quickMode)
          'Finish each token with an exact roll.'
        else
          'Bring all four tokens home with exact rolls to win. No three-sixes penalty.',
        if (mode.startsWith('rush'))
          'Quick online turns last 15 seconds; the board and winning rules are the same.',
      ];

Future<bool> showMatchRules(
  BuildContext context,
  String mode, {
  Widget? matchOptions,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
              child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LocalizedText(
                      switch (mode) {
                        'snakes_ladders' => 'Snakes & Ladders rules',
                        GameSnapshot.quickMode => 'Quick Ludo rules',
                        GameSnapshot.teamMode => '2v2 Ludo rules',
                        _ => 'Ludo rules',
                      },
                      style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 16),
                  if (matchOptions != null) matchOptions,
                  for (final rule in rulesForMode(mode))
                    Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: LocalizedText('•  $rule')),
                  const Divider(),
                  const LocalizedText(
                      'Free entry • Online win +${GameEconomy.onlineWinCoins} coins • Online finish +${GameEconomy.onlineFinishCoins} coins.\nBot practice counts toward missions and badges. Only online matches award coins and rating points. Leaving early earns no coins. Cosmetics never change the odds.'),
                ]),
          )),
          const Divider(height: 1),
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
              child: Row(children: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const LocalizedText('Back')),
                const SizedBox(width: 8),
                Expanded(
                    child: FilledButton(
                        style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 10)),
                        onPressed: () => Navigator.pop(context, true),
                        child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: LocalizedText('Got it — start match')))),
              ])),
        ]),
      ),
    ) ??
    false;
