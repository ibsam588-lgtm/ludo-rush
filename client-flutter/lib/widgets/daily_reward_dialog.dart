import 'package:flutter/material.dart';

import '../data/economy.dart';
import '../l10n/localized_text.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Every claim entry point shows the same live receipt. Dismissing it while
/// waiting leaves the single server request running and updates the wallet.
void showDailyReward(BuildContext context, AppState state) {
  var claim = state.claimDailyReward();
  showDialog<void>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, update) => FutureBuilder<DailyRewardResult>(
        future: claim,
        builder: (context, snapshot) {
          final result = snapshot.connectionState == ConnectionState.done
              ? snapshot.data ?? DailyRewardResult.unavailable
              : null;
          final retry = result == DailyRewardResult.unavailable;
          final awarded = result == DailyRewardResult.claimed;
          final message = switch (result) {
            DailyRewardResult.claimed => 'Daily coins claimed!',
            DailyRewardResult.alreadyClaimed => 'Already claimed today',
            DailyRewardResult.unavailable => 'Could not verify the reward',
            null => 'Checking your daily coins',
          };
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 24,
            ),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 350),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF60116C), Color(0xFF250632)],
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: goldColor, width: 2),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox.square(
                      dimension: 60,
                      child: result == null
                          ? const Padding(
                              padding: EdgeInsets.all(10),
                              child: CircularProgressIndicator(
                                color: goldColor,
                              ),
                            )
                          : Icon(
                              retry
                                  ? Icons.cloud_off_rounded
                                  : awarded
                                  ? state.streakDay == 7
                                        ? Icons.redeem_rounded
                                        : Icons.card_giftcard_rounded
                                  : Icons.check_circle_rounded,
                              size: 56,
                              color: goldColor,
                            ),
                    ),
                    const SizedBox(height: 10),
                    Semantics(
                      liveRegion: true,
                      child: LocalizedText(
                        message,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 21,
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (awarded)
                      Text(
                        '+${state.dailyRewardAmount}',
                        style: const TextStyle(
                          fontSize: 44,
                          fontWeight: FontWeight.w900,
                          color: goldColor,
                        ),
                      ),
                    if (result != null && !retry) ...[
                      const SizedBox(height: 8),
                      LocalizedText(
                        state.streakDay == 7
                            ? 'Day 7 chest opened!'
                            : 'Day ${state.streakDay} of 7',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (int i = 0; i < 7; i++)
                            Expanded(
                              child: Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 1.5,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: i + 1 == state.streakDay
                                      ? goldColor
                                      : Colors.white12,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Column(
                                  children: [
                                    Icon(
                                      i == 6
                                          ? Icons.redeem_rounded
                                          : i < state.streakDay
                                          ? Icons.check_circle_rounded
                                          : Icons.monetization_on_rounded,
                                      size: 17,
                                      color: i + 1 == state.streakDay
                                          ? bgDeep
                                          : goldColor,
                                    ),
                                    const SizedBox(height: 4),
                                    FittedBox(
                                      child: Text(
                                        '${GameEconomy.dailySchedule[i]}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: i + 1 == state.streakDay
                                              ? bgDeep
                                              : Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const LocalizedText(
                        'Claim on consecutive days. A missed day restarts the streak.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                    if (retry)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: LocalizedText(
                          'Check your connection and try again.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white),
                        ),
                      )
                    else if (result != null) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        children: [
                          const LocalizedText(
                            'Coin balance',
                            style: TextStyle(color: Colors.white),
                          ),
                          Text(
                            '${state.coins}',
                            style: const TextStyle(
                              color: goldColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const LocalizedText(
                        'Resets at 00:00 UTC',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70),
                      ),
                    ],
                    const SizedBox(height: 18),
                    if (retry)
                      FilledButton.icon(
                        onPressed: () => update(() {
                          claim = state.claimDailyReward();
                        }),
                        style: FilledButton.styleFrom(
                          backgroundColor: goldColor,
                          foregroundColor: bgDeep,
                        ),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const LocalizedText('Try again'),
                      ),
                    TextButton(
                      onPressed: () => Navigator.pop(dialog),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        minimumSize: const Size(124, 48),
                      ),
                      child: LocalizedText(
                        retry || result == null ? 'Close' : 'Done',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
