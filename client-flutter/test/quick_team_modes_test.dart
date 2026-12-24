import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ludo_rush/services/websocket_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rush/models/game_snapshot.dart';
import 'package:ludo_rush/screens/game_screen.dart';
import 'package:ludo_rush/screens/results_screen.dart';
import 'package:ludo_rush/services/prefs_service.dart';
import 'package:ludo_rush/state/app_state.dart';
import 'package:ludo_rush/theme/app_theme.dart';
import 'package:ludo_rush/widgets/match_rules_sheet.dart';
import 'package:provider/provider.dart';

class _PrivateChannel extends WebSocketService {
  final incoming = StreamController<String>.broadcast();
  @override
  Stream<String> get messages => incoming.stream;
  @override
  void connect(String socketPath) {}
  @override
  void dispose() {
    incoming.close();
    super.dispose();
  }
}

class _PrivateState extends AppState {
  _PrivateState(_PrivateChannel channel, http.Client client)
    : super(
        PrefsService(),
        webSocketService: channel,
        matchmakingClient: client,
      );
  @override
  Future<void> refreshSocial({bool notify = true}) async {}
}

class _FixedRoll implements Random {
  final int value;
  _FixedRoll(this.value);
  int rolls = 0;
  @override
  int nextInt(int max) {
    if (max != 6) return 0;
    rolls++;
    return value - 1;
  }

  @override
  bool nextBool() => false;
  @override
  double nextDouble() => 0;
}

Future<AppState> _play(String mode, {Random? dice}) async {
  final state = AppState(PrefsService(), random: dice ?? _FixedRoll(3))
    ..playerId = 'human'
    ..gameTutorialSeen = true;
  addTearDown(state.dispose);
  await state.startOfflineMatch(mode);
  return state;
}

GameSnapshot _position(
  GameSnapshot s,
  List<List<int>> progress, {
  int? deadline,
  int? turnDeadline,
}) {
  PieceState place(PieceState p) {
    final index = int.parse(p.pieceId.split('_p').last);
    final row = progress.elementAtOrNull(p.seat);
    final n = row?.elementAtOrNull(index) ?? -1;
    return PieceState(
      pieceId: p.pieceId,
      seat: p.seat,
      progress: n,
      trackIndex: n < 0 || n >= 52 ? -1 : (1 + p.seat * 13 + n) % 52,
      state: n < 0
          ? 'yard'
          : n == 57
          ? 'finished'
          : n >= 52
          ? 'home'
          : 'track',
    );
  }

  return GameSnapshot(
    roomId: s.roomId,
    mode: s.mode,
    seats: s.seats,
    pieces: s.pieces.map(place).toList(),
    diceValue: 0,
    currentTurnSeat: 0,
    status: 'playing',
    availableMoves: const [],
    winnerPlayerId: '',
    matchDeadlineAt: deadline ?? s.matchDeadlineAt,
    turnDeadlineAt: turnDeadline ?? s.turnDeadlineAt,
  );
}

Future<void> _screen(WidgetTester tester, AppState state, Widget child) async {
  await tester.binding.setSurfaceSize(const Size(320, 568));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(theme: AppTheme.dark(), home: child),
    ),
  );
  await tester.pump(const Duration(milliseconds: 250));
}

void main() {
  for (final outcome in [
    (
      mode: AppState.quickLudoMode,
      winner: '',
      forfeit: false,
      coins: 15,
      rating: 0,
    ),
    (
      mode: AppState.quickLudoMode,
      winner: 'p1',
      forfeit: false,
      coins: 15,
      rating: -6,
    ),
    (
      mode: AppState.teamLudoMode,
      winner: 'p2',
      forfeit: false,
      coins: 100,
      rating: 12,
    ),
    (
      mode: AppState.teamLudoMode,
      winner: 'p2',
      forfeit: true,
      coins: 0,
      rating: -6,
    ),
  ]) {
    testWidgets('Private room rewards and history for $outcome', (
      tester,
    ) async {
      final channel = _PrivateChannel();
      String? sentMode;
      final state =
          _PrivateState(
              channel,
              MockClient((request) async {
                sentMode = jsonDecode(request.body)['mode'];
                return http.Response(
                  jsonEncode({'code': 'ABC123', 'socketUrl': '/room/test'}),
                  200,
                );
              }),
            )
            ..playerId = 'p0'
            ..authToken = 'test-token';
      await state.createPrivateRoom(outcome.mode);
      await tester.pump();
      expect(sentMode, outcome.mode);
      expect(state.privateInviteCode, 'ABC123');
      final quick = outcome.mode == AppState.quickLudoMode;
      final snapshot = {
        'roomId': 'private',
        'mode': outcome.mode,
        'status': 'playing',
        'currentTurnSeat': 0,
        if (quick) 'matchDeadlineAt': 12345,
        'seats': [
          for (var i = 0; i < (quick ? 2 : 4); i++)
            {'seat': i, 'playerId': 'p$i', 'isBot': outcome.forfeit && i == 0},
        ],
      };
      channel.incoming.add(
        jsonEncode({'type': 'snapshot', 'snapshot': snapshot}),
      );
      await tester.pump();
      expect(state.lastSnapshot!.matchDeadlineAt, quick ? 12345 : 0);
      state.expireLocalTurnIfNeeded();
      expect(
        state.lastSnapshot!.status,
        'playing',
        reason: 'Private room clocks are server authoritative',
      );
      channel.incoming.add(
        jsonEncode({
          'type': 'match_finished',
          'winnerPlayerId': outcome.winner,
          'snapshot': {
            ...snapshot,
            'status': 'finished',
            'winnerPlayerId': outcome.winner,
          },
        }),
      );
      await tester.pump();
      expect(state.lastMatchRewards!.coins, outcome.coins);
      expect(state.lastMatchRewards!.rating, outcome.rating);
      expect(state.lastMatchRewards!.practice, isFalse);
      expect(state.matchHistory.single.won, outcome.rating > 0);
      expect(state.matchHistory.single.draw, outcome.winner.isEmpty);
      state.dispose();
    });
  }

  testWidgets('Quick Ludo keeps its five-minute deadline across bonus rolls', (
    tester,
  ) async {
    final state = await _play(AppState.quickLudoMode, dice: _FixedRoll(6));
    final initial = state.lastSnapshot!;
    expect(initial.pieces, hasLength(4));
    expect(initial.seats, hasLength(2));
    expect(initial.matchDeadlineAt - initial.turnStartedAt, 300000);
    expect(initial.turnDeadlineAt - initial.turnStartedAt, 15000);
    state.rollDice();
    state.movePiece('s0_p0');
    expect(state.lastSnapshot!.currentTurnSeat, 0);
    expect(state.lastSnapshot!.matchDeadlineAt, initial.matchDeadlineAt);
    await tester.pump(const Duration(minutes: 4, seconds: 59));
    expect(state.lastSnapshot!.status, 'playing');
    await tester.pump(const Duration(seconds: 1));
    expect(state.lastSnapshot!.status, 'finished');
    expect(state.lastSnapshot!.didWin(state.playerId), isTrue);
    expect(state.matchHistory.single.won, isTrue);
    expect(state.lastMatchRewards!.practice, isTrue);
    expect(state.lastMatchRewards!.coins, 0);
    await tester.pump(const Duration(milliseconds: 1200));
  });

  testWidgets(
    'Quick Ludo uses home, steps and true draws and blocks late actions',
    (tester) async {
      final dice = _FixedRoll(3);
      final state = await _play(AppState.quickLudoMode, dice: dice);
      final s = state.lastSnapshot!;
      expect(
        _position(s, [
          [57, -1],
          [56, 56],
        ]).quickClockWinner(),
        'human',
      );
      expect(
        _position(s, [
          [30, 8],
          [0, 39],
        ]).quickClockWinner(),
        'local_bot_1',
      );
      state.lastSnapshot = _position(s, [
        [30, 9],
        [0, 39],
      ], deadline: 1);
      state.rollDice();
      expect(state.lastSnapshot!.isDraw, isTrue);
      expect(state.matchHistory.single.draw, isTrue);
      expect(dice.rolls, 0);
      await _screen(tester, state, const ResultsScreen());
      expect(find.text('DRAW'), findsOneWidget);
      expect(find.text('Winner'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      if (state.localMatchActive) state.resign();
      await tester.pump(const Duration(milliseconds: 1200));
    },
  );

  testWidgets(
    'Quick result explains when equal home counts come down to steps',
    (tester) async {
      final state = await _play(AppState.quickLudoMode);
      state.lastSnapshot = _position(state.lastSnapshot!, [
        [30, 8],
        [0, 39],
      ], deadline: 1);
      state.rollDice();
      await _screen(tester, state, const ResultsScreen());
      expect(find.text('Tied on tokens · won by 1 step'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1300));
    },
  );

  testWidgets('Quick Ludo ends immediately when the second token finishes', (
    tester,
  ) async {
    final state = await _play(AppState.quickLudoMode);
    state.lastSnapshot = _position(state.lastSnapshot!, [
      [57, 54],
    ]);
    state.rollDice();
    state.movePiece('s0_p1');
    expect(state.lastSnapshot!.status, 'finished');
    expect(state.lastSnapshot!.winnerPlayerId, state.playerId);
    await tester.pump(const Duration(minutes: 5));
    expect(state.matchHistory, hasLength(1));
  });

  testWidgets('Switching away from a timed match cancels its timer', (
    tester,
  ) async {
    final state = await _play(AppState.quickLudoMode);
    state.resign();
    await state.startOfflineMatch('classic_2p');
    await tester.pump(const Duration(minutes: 5));
    expect(state.lastSnapshot!.status, 'playing');
    expect(state.lastSnapshot!.matchDeadlineAt, 0);
    expect(state.lastSnapshot!.pieces, hasLength(8));
  });

  testWidgets('Team captures protect the ally even on a shared square', (
    tester,
  ) async {
    final state = await _play(AppState.teamLudoMode);
    expect(state.lastSnapshot!.pieces, hasLength(16));
    state.lastSnapshot = _position(state.lastSnapshot!, [
      [15],
      [5],
      [44],
      [31],
    ]);
    state.rollDice();
    state.movePiece('s0_p0');
    final after = state.lastSnapshot!;
    expect(after.pieces.where((p) => p.trackIndex == 19).map((p) => p.seat), [
      0,
      2,
    ]);
    expect(
      after.pieces.where((p) => p.seat.isOdd).every((p) => p.state == 'yard'),
      isTrue,
    );
    expect(after.currentTurnSeat, 0);
  });

  testWidgets(
    'A player finishing their color can help a partner for a shared win',
    (tester) async {
      final state = await _play(AppState.teamLudoMode);
      state.lastSnapshot = _position(state.lastSnapshot!, [
        [57, 57, 57, 54],
        [],
        [57, 57, 57, 54],
      ]);
      state.rollDice();
      expect(state.lastSnapshot!.availableMoves, ['s0_p3']);
      state.movePiece('s0_p3');
      expect(state.lastSnapshot!.status, 'playing');
      expect(state.lastSnapshot!.currentTurnSeat, 1);
      state.lastSnapshot = _position(state.lastSnapshot!, [
        [57, 57, 57, 57],
        [],
        [57, 57, 57, 54],
      ]);
      state.rollDice();
      expect(state.lastSnapshot!.availableMoves, ['s2_p3']);
      state.movePiece('s2_p3');
      final end = state.lastSnapshot!;
      expect(end.status, 'finished');
      expect(end.didWin('human'), isTrue);
      expect(end.didWin('local_bot_2'), isTrue);
      expect(end.didWin('local_bot_1'), isFalse);
      expect(end.didWin('local_bot_3'), isFalse);
      await _screen(tester, state, const ResultsScreen());
      expect(find.text('TEAM VICTORY!'), findsOneWidget);
      expect(find.text('Winner'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      if (state.localMatchActive) state.resign();
      await tester.pump(const Duration(milliseconds: 1200));
    },
  );

  for (final difficulty in ['hard', 'extreme']) {
    testWidgets('$difficulty considers the next player’s possible rolls', (
      tester,
    ) async {
      final dice = _FixedRoll(3);
      final state = await _play('classic_2p', dice: dice);
      state.setMatchDifficulty(difficulty);
      // Hard favors advancing the leader to the star on 9. Extreme sees
      // that this would leave the other token on 15 open to a six from 9.
      state.lastSnapshot = _position(state.lastSnapshot!, [
        [8],
        [1, 44],
      ], turnDeadline: 1);
      state.expireLocalTurnIfNeeded();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 800));
      expect(dice.rolls, 1);
      final positions = state.lastSnapshot!.pieces
          .where((p) => p.seat == 1)
          .take(2)
          .map((p) => p.progress);
      expect(positions, difficulty == 'extreme' ? [4, 44] : [1, 47]);
    });

    testWidgets(
      '$difficulty bot on identical rolls chooses how much progress to capture',
      (tester) async {
        final dice = _FixedRoll(3);
        final state = await _play('classic_2p', dice: dice);
        state.setMatchDifficulty(difficulty);
        // Bot 1 can take red's nearly-home token on 49, or a fresh one on 4.
        // Hard advances its leader. Extreme values the opponent's lost steps.
        state.lastSnapshot = _position(state.lastSnapshot!, [
          [48, 3],
          [32, 39],
        ], turnDeadline: 1);
        state.expireLocalTurnIfNeeded();
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump(const Duration(milliseconds: 800));
        expect(dice.rolls, 1);
        final captured = state.lastSnapshot!.pieces
            .where((p) => p.seat == 0)
            .take(2)
            .singleWhere((p) => p.state == 'yard');
        expect(captured.pieceId, difficulty == 'extreme' ? 's0_p0' : 's0_p1');
        state.resign();
      },
    );
  }

  for (final mode in [AppState.quickLudoMode, AppState.teamLudoMode]) {
    testWidgets('$mode fits a 320x568 phone with visible match details', (
      tester,
    ) async {
      final state = await _play(mode);
      await _screen(tester, state, const GameScreen());
      if (mode == AppState.quickLudoMode) {
        expect(find.byKey(const ValueKey('quick-match-clock')), findsOneWidget);
        expect(find.byKey(const ValueKey('turn-timer')), findsOneWidget);
        expect(rulesForMode(mode).join(' '), contains('5 minutes'));
      } else {
        expect(find.text('Red + Yellow'), findsOneWidget);
        expect(find.text('Ally'), findsOneWidget);
        expect(rulesForMode(mode).join(' '), contains('all eight'));
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      if (state.localMatchActive) state.resign();
      await tester.pump(const Duration(milliseconds: 1200));
    });
  }
}
