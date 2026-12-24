import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rush/services/prefs_service.dart';
import 'package:ludo_rush/state/app_state.dart';
import 'package:ludo_rush/widgets/season_sheet.dart';

void main() {
  Future<AppState> open(
    WidgetTester tester, {
    bool cup = false,
    bool league = false,
    int round = 0,
    bool eliminated = false,
    Size viewport = const Size(320, 568),
    void Function(AppState)? seed,
  }) async {
    await tester.binding.setSurfaceSize(viewport);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = AppState(PrefsService())
      ..playerId = 'test'
      ..avatarPreset = 12;
    addTearDown(state.dispose);
    state.season
      ..round = round
      ..eliminated = eliminated;
    seed?.call(state);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: state.navigatorKey,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.12),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: const Scaffold(body: Text('Lobby')),
      ),
    );
    showSeason(
      state.navigatorKey.currentState!.overlay!.context,
      state,
      cup: cup,
      league: league,
    );
    await tester.pumpAndSettle();
    return state;
  }

  Finder panelScroller(String page) => find
      .descendant(
        of: find.byKey(PageStorageKey('season-$page')),
        matching: find.byType(Scrollable),
      )
      .first;

  Finder duel(int round, int index) =>
      find.byKey(ValueKey('duel-$round-$index'));

  for (var round = 0; round < 3; round++) {
    testWidgets(
      'round $round shows the real draw and a reachable play action at 320px',
      (tester) async {
        final state = await open(tester, cup: true, round: round);
        final stages = state.season.bracket('You');
        expect(
          find
              .text('Play ${['quarterfinal', 'semifinal', 'final'][round]}')
              .hitTestable(),
          findsOneWidget,
        );
        expect(find.text(state.season.cupLevel.toUpperCase()), findsOneWidget);
        expect(find.text('$round / 3 wins'), findsOneWidget);
        for (var r = 0; r < 3; r++) {
          for (var pair = 0; pair < stages[r].length ~/ 2; pair++) {
            final tile = duel(r, pair);
            expect(tile, findsOneWidget);
            final players = stages[r].sublist(pair * 2, pair * 2 + 2);
            if (players.first.isEmpty) {
              expect(
                find.descendant(of: tile, matching: find.text('TBD')),
                findsNWidgets(2),
              );
            } else {
              for (final name in players) {
                expect(
                  find.descendant(of: tile, matching: find.text(name)),
                  findsOneWidget,
                );
              }
            }
            expect(
              find.descendant(
                of: tile,
                matching: find.byIcon(Icons.check_rounded),
              ),
              r < round ? findsOneWidget : findsNothing,
            );
          }
        }
        expect(
          tester.getCenter(duel(0, 0)).dx,
          lessThan(tester.getCenter(duel(1, 0)).dx),
        );
        final q1 = tester.getCenter(duel(0, 0)).dy,
            q2 = tester.getCenter(duel(0, 1)).dy;
        expect(tester.getCenter(duel(1, 0)).dy, closeTo((q1 + q2) / 2, .1));
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final out in [true, false]) {
    testWidgets(
      'completed bracket reports its winner then resets on request (eliminated $out)',
      (tester) async {
        final state = await open(
          tester,
          cup: true,
          round: out ? 1 : 3,
          eliminated: out,
          seed: (s) => s.season.cups = out ? 0 : 1,
        );
        final won = state.season.bracket('You').last.single;
        expect(find.text('Winner  •  $won'), findsOneWidget);
        expect(
          find.text(
            out ? 'Season cup  •  Knocked out' : 'Season cup  •  Cup champion!',
          ),
          findsOneWidget,
        );
        expect(find.text('TBD'), findsNothing);
        final attempts = state.season.attempts;
        await tester.tap(find.text('Draw new bracket'));
        await tester.pumpAndSettle();
        expect(state.season.attempts, attempts + 1);
        expect(state.season.round, 0);
        expect(find.text('Play quarterfinal').hitTestable(), findsOneWidget);
        expect(find.text('TBD'), findsNWidgets(6));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'actual mission counts and unlocked badges stay in sync with the season',
    (tester) async {
      final state = await open(
        tester,
        seed: (s) {
          s.season
            ..captures = 3
            ..wins = 1
            ..lifetimeWins = 1
            ..lifetimeCaptures = 10
            ..stars = 1;
        },
      );
      expect(find.text('Daily missions'), findsOneWidget);
      expect(find.text('3 / 3'), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);
      expect(find.text('0 / 1'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('2 / 7'),
        180,
        scrollable: panelScroller('missions'),
      );
      expect(find.text('2 / 7'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Cup winner'),
        200,
        scrollable: panelScroller('missions'),
      );
      expect(find.text('Win a season cup'), findsOneWidget);
      expect(state.season.cups, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'league promotion and standings use the real rating and competitors',
    (tester) async {
      await open(
        tester,
        league: true,
        viewport: const Size(390, 844),
        seed: (s) {
          s.rating = 1248;
          s.friends = const [
            SocialPlayer(id: 'a', displayName: 'Rival', rating: 1510),
            SocialPlayer(id: 'b', displayName: 'Opponent', rating: 995),
          ];
        },
      );
      expect(find.text('2 points to Gold'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('tier-silver')),
          matching: find.text('You'),
        ),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Opponent'),
        180,
        scrollable: panelScroller('leagues'),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.text('Rival')).dy,
        lessThan(tester.getCenter(find.text('Opponent')).dy),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
