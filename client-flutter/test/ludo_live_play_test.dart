import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rush/models/game_snapshot.dart';
import 'package:ludo_rush/models/ludo_landing.dart';
import 'package:ludo_rush/screens/game_screen.dart';
import 'package:ludo_rush/services/prefs_service.dart';
import 'package:ludo_rush/state/app_state.dart';
import 'package:ludo_rush/theme/app_theme.dart';
import 'package:ludo_rush/widgets/ludo_board.dart';
import 'package:provider/provider.dart';

GameSnapshot table(
  List<List<int>> positions, {
  String mode = 'classic_2p',
  int turn = 0,
  int die = 6,
}) {
  final seat =
      mode == AppState.teamLudoMode && positions[turn].every((n) => n == 57)
      ? (turn + 2) % 4
      : turn;
  return GameSnapshot(
    roomId: 'preview',
    mode: mode,
    currentTurnSeat: turn,
    diceValue: die,
    status: 'playing',
    winnerPlayerId: '',
    seats: [
      for (var i = 0; i < positions.length; i++)
        SeatState(
          seat: i,
          playerId: i == 0 ? 'player' : 'local_bot_$i',
          displayName: i == 0 ? 'Guest' : 'Bot',
          isBot: i != 0,
        ),
    ],
    pieces: [
      for (var i = 0; i < positions.length; i++)
        for (final p in positions[i].asMap().entries)
          PieceState(
            pieceId: 's${i}_p${p.key}',
            seat: i,
            progress: p.value,
            state: p.value < 0
                ? 'yard'
                : p.value >= 57
                ? 'finished'
                : p.value >= 52
                ? 'home'
                : 'track',
            trackIndex: p.value < 0 || p.value >= 52
                ? -1
                : (1 + 13 * i + p.value) % 52,
          ),
    ],
    availableMoves: [
      for (final p in positions[seat].asMap().entries)
        if (p.value + die <= 57) 's${seat}_p${p.key}',
    ],
    matchDeadlineAt: DateTime.now().millisecondsSinceEpoch + 210000,
    turnDeadlineAt: DateTime.now().millisecondsSinceEpoch + 15000,
  );
}

void main() {
  test(
    'Previews match track, safety, captures, exact home, and duplicates',
    () {
      final s = table([
        [4, 15, 51, -1],
        [49, 49, 8, -1],
      ]);
      final moves = LudoLanding.choices(s, 0);
      expect(moves.map((m) => m.kind), [
        LandingKind.capture,
        LandingKind.safe,
        LandingKind.finish,
        LandingKind.safe,
      ]);
      expect(moves.first.captures, 2);
      expect(moves[1].captures, 0);
      expect(moves[2].target.progress, 57);
      expect(moves.last.target.trackIndex, 1);
      expect(LudoLanding.choices(s, 1), isEmpty);
      expect(LudoLanding.choices(s, null), isEmpty);
      final grouped = LudoLanding.choices(
        table([
          [-1, -1, -1, -1],
          [],
        ]),
        0,
      );
      expect(grouped.single.sources.length, 4);
    },
  );

  test('A partner is safe and an assisted partner uses the right lane', () {
    final s = table([
      [4],
      [],
      [36],
      [],
    ], mode: AppState.teamLudoMode);
    expect(LudoLanding.choices(s, 0).single.kind, LandingKind.move);
    final assisted = table([
      [57, 57, 57, 57],
      [],
      [0],
      [],
    ], mode: AppState.teamLudoMode);
    expect(LudoLanding.choices(assisted, 0).single.target.trackIndex, 33);
  });

  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(430, 932),
    const Size(768, 1024),
    const Size(844, 390),
  ]) {
    testWidgets(
      'Quick scores update when the user chooses a landing at $size',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final state = AppState(PrefsService())
          ..playerId = 'player'
          ..localMatchActive = true
          ..autoRollEnabled = true
          ..lastSnapshot = table([
            [4, 15],
            [49, -1],
          ], mode: AppState.quickLudoMode);
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: state,
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: const GameScreen(),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Bot leads'), findsOneWidget);
        expect(find.text('Choose a token'), findsOneWidget);
        final scroll = tester.state<ScrollableState>(
          find
              .descendant(
                of: find.byKey(const ValueKey('match-board-scroll')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(scroll.position.maxScrollExtent, 0);
        if (size.height > size.width) {
          final board = tester.getRect(find.byType(LudoBoard));
          final controls = tester.getRect(
            find.byKey(const ValueKey('landing-1')),
          );
          expect(board.bottom, lessThan(controls.top));
          expect(
            board.top,
            greaterThan(
              tester.getBottomLeft(find.byKey(const ValueKey('turn-timer'))).dy,
            ),
          );
        }
        expect(find.text('21 steps'), findsOneWidget);
        expect(find.text('50 steps'), findsOneWidget);
        expect(find.text('Safe'), findsOneWidget);
        expect(find.text('Capture'), findsOneWidget);
        expect(state.lastSnapshot!.diceValue, 6);
        await tester.tap(find.byKey(const ValueKey('landing-1')));
        await tester.pump();
        expect(find.text('You lead'), findsOneWidget);
        expect(find.text('27 steps'), findsOneWidget);
        expect(state.lastSnapshot!.pieces[2].state, 'yard');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        state.dispose();
      },
    );
  }

  testWidgets('A tap at the numbered destination chooses the matching token', (
    tester,
  ) async {
    String? chosen;
    final board = LudoBoard(
      snapshot: table([
        [4, 15],
        [49, -1],
      ]),
      mySeat: 0,
      onPieceTap: (id) => chosen = id,
      boardTheme: 'classic',
      animate: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Center(child: SizedBox.square(dimension: 300, child: board)),
      ),
    );
    final start = tester.getTopLeft(find.byType(LudoBoard));
    // Classic board has a 13/600 border. Index 11 is cell (0,8).
    final cell = (300 - 13) / 15;
    await tester.tapAt(start + Offset(6.5 + cell * .5, 6.5 + cell * 8.5));
    expect(chosen, 's0_p0');
  });
}
