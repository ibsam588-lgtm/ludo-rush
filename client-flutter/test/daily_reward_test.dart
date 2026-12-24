import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ludo_rush/screens/home_screen.dart';
import 'package:ludo_rush/services/prefs_service.dart';
import 'package:ludo_rush/state/app_state.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

String get today => DateTime.now().toUtc().toIso8601String().substring(0, 10);
http.Response receipt({bool claimed = true, int coins = 650}) => http.Response(
  jsonEncode({'claimed': claimed, 'periodKey': today, 'coins': coins}),
  200,
);

AppState signedIn(PrefsService prefs) => AppState(prefs)
  ..startChoiceSeen = true
  ..playerId = 'test-player'
  ..authToken = 'test-token';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'two taps share one authenticated claim, cache the UTC day and credit once',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PrefsService();
      await prefs.init();
      final state = signedIn(prefs);
      addTearDown(state.dispose);
      var requests = 0;
      await http.runWithClient(
        () async {
          final one = state.claimDailyReward();
          final two = state.claimDailyReward();
          expect(two, same(one));
          expect(await one, DailyRewardResult.claimed);
          expect(state.canClaimDailyReward, isFalse);
          expect(state.coins, 650);
          expect(prefs.coins, 650);
          expect(prefs.lastDailyRewardDate, today);
          expect(
            await state.claimDailyReward(),
            DailyRewardResult.alreadyClaimed,
          );
          expect(requests, 1);
          state.playerId = 'second-account';
          expect(state.canClaimDailyReward, isTrue);
        },
        () => MockClient((r) async {
          requests++;
          expect(r.url.path, '/api/v1/social/rewards/daily');
          expect(r.method, 'POST');
          expect(r.headers['authorization'], 'Bearer test-token');
          return receipt();
        }),
      );
    },
  );

  test(
    'empty replies leave the wallet intact and a retry syncs a previous claim',
    () async {
      final state = signedIn(PrefsService());
      addTearDown(state.dispose);
      int attempts = 0;
      await http.runWithClient(
        () async {
          expect(await state.claimDailyReward(), DailyRewardResult.unavailable);
          expect(state.coins, 500);
          expect(state.canClaimDailyReward, isTrue);
          expect(
            await state.claimDailyReward(),
            DailyRewardResult.alreadyClaimed,
          );
          expect(state.coins, 950);
          expect(state.canClaimDailyReward, isFalse);
        },
        () => MockClient(
          (r) async => ++attempts == 1
              ? http.Response('', 200)
              : receipt(claimed: false, coins: 950),
        ),
      );
    },
  );

  test(
    'a delayed lobby refresh cannot replace a newer daily wallet balance',
    () async {
      final state = signedIn(PrefsService());
      addTearDown(state.dispose);
      final delayed = Completer<http.Response>();
      await http.runWithClient(
        () async {
          final refresh = state.refreshSocial();
          expect(await state.claimDailyReward(), DailyRewardResult.claimed);
          delayed.complete(http.Response('{"coins":500}', 200));
          await refresh;
          expect(state.coins, 650);
        },
        () => MockClient(
          (r) async => r.url.path.endsWith('overview')
              ? await delayed.future
              : receipt(),
        ),
      );
    },
  );

  test('new guest obtains an identity before redeeming the reward', () async {
    final state = AppState(PrefsService());
    addTearDown(state.dispose);
    await http.runWithClient(
      () async {
        expect(await state.claimDailyReward(), DailyRewardResult.claimed);
        expect(state.coins, 650);
      },
      () => MockClient((r) async {
        if (r.url.path.endsWith('/auth/guest')) {
          return http.Response(
            '{"token":"guest-token","player":{"id":"guest-id"}}',
            201,
          );
        }
        expect(r.headers['authorization'], 'Bearer guest-token');
        expect(jsonDecode(r.body)['playerId'], 'guest-id');
        return receipt();
      }),
    );
  });

  testWidgets(
    'Daily +150 shows pending, offline retry, receipt and claimed state on a narrow phone',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final state = signedIn(PrefsService());
      final delayed = Completer<http.Response>();
      int attempts = 0;
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            ChangeNotifierProvider.value(
              value: state,
              child: const MaterialApp(home: HomeScreen()),
            ),
          );
          Future<void> transition() async {
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            await tester.pump();
          }

          await tester.tap(find.text('Daily +150'));
          await transition();
          expect(find.text('Checking your daily coins'), findsOneWidget);
          delayed.complete(http.Response('', 503));
          await transition();
          expect(find.text('Could not verify the reward'), findsOneWidget);
          await tester.tap(find.text('Try again'));
          await transition();
          expect(find.text('Daily coins claimed!'), findsOneWidget);
          expect(find.text('+150'), findsOneWidget);
          expect(find.text('650'), findsWidgets);
          await tester.tap(find.text('Done'));
          await transition();
          await tester.tap(find.text('Claimed'));
          await transition();
          expect(find.text('Already claimed today'), findsOneWidget);
          expect(attempts, 2);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          state.dispose();
        },
        () => MockClient(
          (r) async => ++attempts == 1 ? await delayed.future : receipt(),
        ),
      );
    },
  );
}
