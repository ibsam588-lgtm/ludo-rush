import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rush/models/game_snapshot.dart';
import 'package:ludo_rush/screens/game_screen.dart';
import 'package:ludo_rush/screens/home_screen.dart';
import 'package:ludo_rush/services/prefs_service.dart';
import 'package:ludo_rush/state/app_state.dart';
import 'package:ludo_rush/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FixedDice implements Random {
  @override
  int nextInt(int max) => max == 6 ? 2 : 0;
  @override
  double nextDouble() => 0;
  @override
  bool nextBool() => false;
}

Future<void> _pumpHome(WidgetTester tester, AppState state) async {
  await tester.binding.setSurfaceSize(const Size(320, 568));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: state,
      child: MaterialApp(
        navigatorKey: state.navigatorKey,
        theme: AppTheme.dark(),
        home: const HomeScreen(),
        routes: {'/game': (_) => const GameScreen()},
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _tap(WidgetTester tester, String label) async {
  final button = find.text(label);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets(
    'small phones show bot options, remember a confirmed choice and identify the bot',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PrefsService();
      await prefs.init();
      final state = AppState(prefs)..startChoiceSeen = true;
      addTearDown(state.dispose);
      await _pumpHome(tester, state);

      expect(find.text('Solo vs Bot').hitTestable(), findsOneWidget);
      await _tap(tester, 'Offline');
      for (final option in ['Easy', 'Medium', 'Hard', 'Extreme']) {
        expect(find.text(option).hitTestable(), findsOneWidget);
      }
      await _tap(tester, 'Easy');
      expect(find.textContaining('at random'), findsOneWidget);
      await _tap(tester, 'Back');
      expect(state.lastSnapshot, isNull);
      expect(prefs.matchDifficulty, 'medium');

      await _tap(tester, 'Solo vs Bot');
      await _tap(tester, 'Hard');
      await _tap(tester, 'Got it — start match');
      await tester.pump(const Duration(milliseconds: 400));
      expect(state.localMatchActive, isTrue);
      expect(state.matchDifficulty, 'hard');
      expect(prefs.matchDifficulty, 'hard');
      expect(find.text('Bot'), findsOneWidget);
      expect(find.text('Hard'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'online rules and automatic Snakes moves have no skill selector',
    (tester) async {
      final state = AppState(PrefsService())..startChoiceSeen = true;
      addTearDown(state.dispose);
      await _pumpHome(tester, state);
      await _tap(tester, '2 Player');
      expect(find.text('Ludo rules'), findsOneWidget);
      expect(find.text('Bot difficulty'), findsNothing);
      await _tap(tester, 'Back');

      final start = state.startOfflineMatch(AppState.snakesLaddersMode);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Snakes & Ladders rules'), findsOneWidget);
      expect(find.text('Bot difficulty'), findsNothing);
      await _tap(tester, 'Back');
      await start;
      expect(state.lastSnapshot, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('several bots get distinct labels without changing human names', (
    tester,
  ) async {
    final state = AppState(PrefsService())..displayName = 'Talbot';
    addTearDown(state.dispose);
    await state.startOfflineMatch('classic_4p');
    final seats = state.lastSnapshot!.seats;
    expect(seats.map(state.publicSeatName), [
      'Talbot',
      'Bot 1',
      'Bot 2',
      'Bot 3',
    ]);
    expect(state.publicDisplayName('Maya', playerId: 'bot_2'), 'Bot');
    expect(state.publicDisplayName('RobotFan', playerId: 'u_2'), 'RobotFan');
  });

  for (final choice in {
    'easy': 'first',
    'medium': 'lead',
    'hard': 'safe',
  }.entries) {
    testWidgets('${choice.key} bot makes its own choice on the same roll', (
      tester,
    ) async {
      final state = AppState(PrefsService(), random: _FixedDice())
        ..playerId = 'human'
        ..setMatchDifficulty(choice.key);
      addTearDown(state.dispose);
      await state.startOfflineMatch('classic_2p');
      // Bot rolls a three. Its leading token would move to square 49 where
      // a human on 47 could take it. The middle token can advance safely.
      PieceState token(String id, int seat, int progress, int track) =>
          PieceState(
            pieceId: id,
            seat: seat,
            state: 'track',
            progress: progress,
            trackIndex: track,
          );
      final pieces = [
        token('human', 0, 46, 47),
        token('first', 1, 0, 14),
        token('safe', 1, 8, 22),
        token('lead', 1, 32, 46),
      ];
      state.lastSnapshot = GameSnapshot(
        seats: state.lastSnapshot!.seats,
        pieces: pieces,
        diceValue: 0,
        currentTurnSeat: 0,
        status: 'playing',
        availableMoves: const [],
        winnerPlayerId: '',
        mode: 'classic_2p',
        turnDeadlineAt: 1,
      );
      state.expireLocalTurnIfNeeded();
      await tester.pump(const Duration(milliseconds: 700));
      expect(state.lastSnapshot!.diceValue, 3);
      expect(state.lastSnapshot!.currentTurnSeat, 1);
      await tester.pump(const Duration(milliseconds: 800));
      final after = state.lastSnapshot!.pieces;
      for (var i = 0; i < pieces.length; i++) {
        final moved = pieces[i].pieceId == choice.value;
        expect(after[i].progress, pieces[i].progress + (moved ? 3 : 0));
      }
      expect(state.lastSnapshot!.currentTurnSeat, 0);
    });
  }
}
