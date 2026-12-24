import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ludo_rush/models/game_snapshot.dart';
import 'package:ludo_rush/models/season_progress.dart';
import 'package:ludo_rush/screens/home_screen.dart';
import 'package:ludo_rush/screens/results_screen.dart';
import 'package:ludo_rush/services/prefs_service.dart';
import 'package:ludo_rush/services/soundtrack_service.dart';
import 'package:ludo_rush/state/app_state.dart';
import 'package:ludo_rush/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void position(AppState state, {bool capturing = false}) {
  final snap = state.lastSnapshot!;
  const id = 's0_p0';
  PieceState place(PieceState piece) {
    final me = piece.seat == 0;
    final mover = piece.pieceId == id;
    if (capturing) {
      if (!mover && piece.pieceId != 's1_p0') return piece;
      return PieceState(
        pieceId: piece.pieceId,
        seat: piece.seat,
        state: 'track',
        progress: me ? 15 : 3,
        trackIndex: me ? 16 : 17,
      );
    }
    if (!me) return piece;
    return PieceState(
      pieceId: piece.pieceId,
      seat: 0,
      state: mover ? 'home' : 'finished',
      progress: mover ? 56 : 57,
      trackIndex: -1,
    );
  }

  state.lastSnapshot = GameSnapshot(
    roomId: snap.roomId,
    mode: snap.mode,
    seats: snap.seats,
    pieces: snap.pieces.map(place).toList(),
    diceValue: 1,
    currentTurnSeat: 0,
    status: 'playing',
    availableMoves: const [id],
    winnerPlayerId: '',
  );
  state.movePiece(id);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'three real results advance one knockout bracket, save badges and keep practice free',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PrefsService();
      await prefs.init();
      final state = AppState(prefs)
        ..playerId = 'a'
        ..matchDifficulty = 'easy';
      addTearDown(state.dispose);
      final initialCoins = state.coins;
      final opponents = <String>{};
      for (final level in ['medium', 'hard', 'extreme']) {
        final expected = state.season.opponent;
        await state.startCupRound();
        expect(state.isCupMatch, isTrue);
        expect(state.activeDifficulty, level);
        expect(state.matchDifficulty, 'easy');
        expect(state.publicSeatName(state.lastSnapshot!.seats[1]), expected);
        opponents.add(expected);
        position(state);
        expect(state.lastSnapshot!.status, 'finished');
        expect(state.lastMatchRewards!.practice, isTrue);
        final progress = state.lastMatchRewards!.progress;
        expect(progress.stars, level == 'extreme' ? 0 : 1);
        expect(progress.badges, switch (level) {
          'medium' => ['First win'],
          'hard' => <String>[],
          _ => ['Giant slayer', 'Cup winner'],
        });
        expect(
          state.season.finish(state.lastSnapshot!, 'a', cup: true),
          isFalse,
        );
      }
      expect(opponents, hasLength(3));
      expect(state.coins, initialCoins);
      expect(state.rating, 1000);
      expect(state.wins, 0);
      expect(state.season.stars, 2);
      expect(state.season.bracket('Me').last.single, 'Me');
      final again = AppState(prefs)..playerId = 'a';
      addTearDown(again.dispose);
      expect(again.season.cups, 1);
      expect(again.season.badges(0).last.unlocked, isTrue);
      expect(again.season.extremeWin, isTrue);
      again.playerId = 'another';
      expect(again.season.cups, 0);
      state.restartCup();
      await state.startCupRound();
      state.resign();
      expect(state.season.eliminated, isTrue);
      expect(state.season.bracket('Me').last.single, isNot('Me'));
      await state.startOfflineMatch('classic_2p');
      expect(state.isCupMatch, isFalse);
      expect(state.activeDifficulty, 'easy');
    },
  );

  test(
    'actual captures award one star even on repeated moves and UTC midnight rotates goals',
    () async {
      final state = AppState(PrefsService())..playerId = 'a';
      addTearDown(state.dispose);
      await state.startOfflineMatch('classic_2p');
      for (int i = 0; i < 4; i++) {
        position(state, capturing: true);
      }
      expect(state.season.lifetimeCaptures, 4);
      expect(state.season.stars, 1);
      final q = SeasonProgress.load('{}', DateTime.utc(2026, 3, 29))
        ..stars = 3
        ..captures = 3
        ..round = 2
        ..cups = 1;
      final tomorrow = SeasonProgress.load(
        q.encode(),
        DateTime.utc(2026, 3, 30),
      );
      expect(tomorrow.captures, 0);
      expect(tomorrow.stars, 3);
      expect(tomorrow.opponent, q.opponent);
      final april = SeasonProgress.load(q.encode(), DateTime.utc(2026, 4, 1));
      expect(april.stars, 0);
      expect(april.round, 0);
      expect(april.cups, 1);
      expect(SeasonProgress.load('malformed', DateTime.now()).round, 0);
    },
  );

  testWidgets('small phone shows actual match gains and one-tap replay', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = AppState(PrefsService())..playerId = 'a';
    addTearDown(state.dispose);
    await state.startOfflineMatch('classic_2p');
    for (int i = 0; i < 3; i++) {
      position(state, capturing: true);
    }
    position(state);
    final receipt = state.lastMatchRewards!.progress;
    expect(receipt.captures, 3);
    expect(receipt.stars, 2);
    expect(receipt.badges, ['First win']);
    expect(receipt.advanced.map((m) => m.count), [3, 1, 1]);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: MaterialApp(theme: AppTheme.dark(), home: const ResultsScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('+2 season stars'), findsOneWidget);
    expect(find.text('First win'), findsOneWidget);
    expect(find.text('Rematch').hitTestable(), findsOneWidget);
    expect(find.text('Back to Lobby').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await state.startOfflineMatch('classic_2p');
    expect(state.lastMatchRewards, isNull);
    position(state);
    final second = state.lastMatchRewards!.progress;
    expect(second.stars, 1);
    expect(second.badges, isEmpty);
    expect(second.captures, 0);
    expect(second.advanced.single.title, 'Win 2 matches');
    expect(receipt.advanced[1].count, 1);
    await tester.pump(const Duration(milliseconds: 1300));
  });

  test(
    'league boundaries and three distinct tracks for every music selection',
    () {
      for (final tier in RankedLeague.values) {
        expect(RankedLeague.forRating(tier.minimum), tier);
        if (tier.index > 0)
          expect(RankedLeague.forRating(tier.minimum - 1).next, tier);
      }
      for (final id in SoundtrackCatalog.ids) {
        final routes = {'/home', '/game', '/results'};
        final tracks = routes
            .map((route) => SoundtrackCatalog.forPage(id, route, won: true))
            .toSet();
        expect(tracks.length, 3);
        expect(tracks.every(SoundtrackCatalog.assets.containsKey), isTrue);
        expect(SoundtrackCatalog.forPage(id, '/shop'), id);
      }
    },
  );

  test(
    'server overview previews the day-seven chest and one authenticated claim updates the balance',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PrefsService();
      await prefs.init();
      final state = AppState(prefs)
        ..playerId = 'a'
        ..authToken = 'test';
      addTearDown(state.dispose);
      var posts = 0;
      final status = {
        'streakDay': 7,
        'amount': 500,
        'periodKey': SeasonProgress.utcDay(DateTime.now()),
      };
      await http.runWithClient(
        () async {
          await state.refreshSocial();
          expect(state.canClaimDailyReward, isTrue);
          expect(state.dailyRewardAmount, 500);
          expect(state.league, RankedLeague.diamond);
          expect(await state.claimDailyReward(), DailyRewardResult.claimed);
          expect(state.coins, 1000);
          expect(state.streakDay, 7);
          expect(prefs.streakDay, 7);
          expect(
            await state.claimDailyReward(),
            DailyRewardResult.alreadyClaimed,
          );
          expect(posts, 1);
        },
        () => MockClient((req) async {
          if (req.method == 'GET')
            return http.Response(
              jsonEncode({
                'coins': 500,
                'rating': 1520,
                'daily': {...status, 'claimed': false},
              }),
              200,
            );
          posts++;
          return http.Response(
            jsonEncode({...status, 'coins': 1000, 'claimed': true}),
            200,
          );
        }),
      );
    },
  );

  for (final action in ['Quick Ludo', 'Teams', 'Season Cup']) {
    testWidgets('compact lobby launches $action with a real board', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final state = AppState(PrefsService())
        ..playerId = 'p'
        ..startChoiceSeen = true;
      addTearDown(state.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: MaterialApp(
            navigatorKey: state.navigatorKey,
            theme: AppTheme.dark(),
            home: const HomeScreen(),
            routes: {'/game': (_) => const Text('Live table')},
          ),
        ),
      );
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pump();
        await tester.tap(target);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 550));
      }

      expect(find.text(action).hitTestable(), findsOneWidget);
      await tap(find.text(action));
      if (action == 'Season Cup') await tap(find.text('Play quarterfinal'));
      await tester.pump(const Duration(milliseconds: 550));
      expect(find.text('Got it — start match').hitTestable(), findsOneWidget);
      expect(find.text('Back').hitTestable(), findsOneWidget);
      await tap(find.text('Got it — start match'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Live table'), findsOneWidget);
      expect(state.isCupMatch, action == 'Season Cup');
      expect(state.lastSnapshot!.isQuick, action == 'Quick Ludo');
      expect(state.lastSnapshot!.isTeam, action == 'Teams');
      expect(tester.takeException(), isNull);
      state.resign();
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'first-time practice requires actual rolls and token taps before the rules, and is replayable',
    (tester) async {
      final state = AppState(PrefsService())
        ..playerId = 'a'
        ..gameTutorialSeen = false
        ..startChoiceSeen = true;
      addTearDown(state.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: MaterialApp(
            navigatorKey: state.navigatorKey,
            theme: AppTheme.dark(),
            home: const HomeScreen(),
          ),
        ),
      );
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pump();
        await tester.tap(target);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
      }

      await tap(find.text('Offline'));
      expect(find.text('Your first Ludo match'), findsOneWidget);
      for (int i = 0; i < 3; i++) {
        await tap(find.byKey(const Key('lesson-roll')));
        expect(find.textContaining('Rolled '), findsOneWidget);
        await tap(find.byKey(const Key('lesson-piece')));
        if (i == 1) await tap(find.text('Try finishing'));
      }
      expect(find.textContaining('Home!'), findsOneWidget);
      expect(state.season.captures, 0);
      expect(state.lastSnapshot, isNull);
      await tap(find.text('Let’s play'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(state.gameTutorialSeen, isTrue);
      expect(find.text('Ludo rules'), findsOneWidget);
      await tap(find.text('Back'));
      await tap(find.byIcon(Icons.school_rounded));
      expect(find.text('Roll'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final mode in [AppState.quickLudoMode, AppState.teamLudoMode]) {
    testWidgets('online selector requests the correct queue for $mode', (
      tester,
    ) async {
      final style = mode == AppState.teamLudoMode ? 'Teams' : 'Quick Ludo';
      final requested = <String>[];
      final state =
          AppState(
              PrefsService(),
              matchmakingClient: MockClient((request) async {
                if (request.url.path.endsWith('/quick')) {
                  requested.add(jsonDecode(request.body)['mode'] as String);
                  return http.Response(
                    '{"status":"waiting","ticketId":"ticket"}',
                    200,
                  );
                }
                return http.Response('{}', 200);
              }),
            )
            ..playerId = 'player'
            ..authToken = 'session'
            ..startChoiceSeen = true;
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: MaterialApp(
            navigatorKey: state.navigatorKey,
            theme: AppTheme.dark(),
            home: const HomeScreen(),
            routes: {'/matchmaking': (_) => const Text('Looking for players')},
          ),
        ),
      );
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pump();
        await tester.tap(target);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      await tap(find.text(style));
      await tap(
        find.descendant(
          of: find.byKey(const Key('special-play-style')),
          matching: find.text('Online'),
        ),
      );
      expect(find.text('Bot difficulty'), findsNothing);
      await tap(find.text('Got it — start match'));
      expect(requested, [mode]);
      expect(state.localMatchActive, isFalse);
      expect(state.connecting, isTrue);
      state.cancelMatchmaking();
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  }
  testWidgets(
    'joining by code shows the actual team rules and backs out before connecting',
    (tester) async {
      final state =
          AppState(
              PrefsService(),
              matchmakingClient: MockClient(
                (req) async => http.Response(
                  '{"mode":"team_4p","socketUrl":"/api/v1/rooms/room_a/socket"}',
                  200,
                ),
              ),
            )
            ..playerId = 'a'
            ..authToken = 't'
            ..startChoiceSeen = true;
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: MaterialApp(
            navigatorKey: state.navigatorKey,
            theme: AppTheme.dark(),
            home: const HomeScreen(),
            routes: {'/matchmaking': (_) => const Text('Joining table')},
          ),
        ),
      );
      await state.joinPrivateRoom('000001');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      expect(find.text('2v2 Ludo rules'), findsOneWidget);
      await tester.ensureVisible(find.text('Back'));
      await tester.pump();
      await tester.tap(find.text('Back'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      await tester.pump(const Duration(milliseconds: 550));
      expect(state.connecting, isFalse);
      expect(state.privateInviteCode, isNull);
      expect(find.text('Private'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    },
  );
}
