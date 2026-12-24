import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ludo_rush/screens/home_screen.dart';
import 'package:ludo_rush/services/prefs_service.dart';
import 'package:ludo_rush/services/websocket_service.dart';
import 'package:ludo_rush/state/app_state.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<PrefsService> _prefs([Map<String, Object> saved = const {}]) async {
  SharedPreferences.setMockInitialValues({
    'music_enabled': false,
    'sound_effects_enabled': false,
    ...saved,
  });
  final prefs = PrefsService();
  await prefs.init();
  return prefs;
}

Future<AppState> _load(PrefsService prefs, {WebSocketService? socket}) async {
  final state = AppState(prefs, webSocketService: socket);
  addTearDown(state.dispose);
  await http.runWithClient(
    state.init,
    () => MockClient((_) async => http.Response('{}', 503)),
  );
  await Future<void>.delayed(Duration.zero);
  return state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Play as guest uses Guest after automatic sign-in', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final prefs = await _prefs();
    final socket = WebSocketService();
    final requests = <String>[];
    final state =
        AppState(
            prefs,
            webSocketService: socket,
            matchmakingClient: MockClient((request) async {
              requests.add(jsonDecode(request.body)['displayName'] as String);
              return http.Response('{}', 503);
            }),
          )
          ..playerId = 'auto-created'
          ..authToken = 'session';
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.tap(find.text('Play as guest'));
    await tester.pump();
    expect(find.text('Play as guest'), findsNothing);
    expect(find.text('Guest'), findsOneWidget);
    expect(find.text('Ibsam'), findsNothing);
    expect(prefs.startChoiceSeen, isTrue);
    expect(prefs.displayName, 'Guest');
    expect(socket.displayName, 'Guest');
    expect(requests, ['Guest']);
    state.cancelMatchmaking();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('sign-up starts with an empty name', (tester) async {
    final state = AppState(PrefsService());
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.tap(find.text('Sign up'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      isEmpty,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final name in [' ', 'Ludo Player', 'Ibsam']) {
    test(
      'legacy anonymous "$name" becomes Guest without losing progress',
      () async {
        final prefs = await _prefs({
          'display_name': name,
          'player_id': 'player_a',
          'auth_token': 'saved',
          'coins': 1700,
          'games_played': 17,
          'wins': 10,
        });
        final socket = WebSocketService();
        final state = await _load(prefs, socket: socket);
        expect(state.shouldShowStartChoice, isFalse);
        expect(state.displayName, 'Guest');
        expect(prefs.displayName, 'Guest');
        expect(socket.displayName, 'Guest');
        expect(state.publicDisplayName('Ibsam', playerId: 'player_a'), 'Guest');
        expect(state.publicDisplayName('Ibsam', playerId: 'player_b'), 'Ibsam');
        expect(state.playerId, 'player_a');
        expect(state.authToken, 'saved');
        expect(state.coins, 1700);
        expect(state.gamesPlayed, 17);
        expect(state.wins, 10);
        await state.startOfflineMatch('classic_2p');
        expect(state.lastSnapshot!.seats.first.displayName, 'Guest');
        expect(state.lastSnapshot!.seats.first.playerId, 'player_a');
      },
    );
  }

  test('old profile edits and other genuine names survive migration', () async {
    for (final name in ['Ibsam', 'Mary']) {
      final prefs = await _prefs({
        'display_name': name,
        if (name == 'Ibsam') 'avatar_preset': 0,
      });
      final state = await _load(prefs);
      expect(state.displayName, name);
      expect(state.isGuest, isFalse);
      expect(state.shouldShowStartChoice, isFalse);
    }
  });

  test(
    'a late guest response cannot undo an explicit name on sign-up',
    () async {
      final prefs = await _prefs();
      final state = AppState(prefs);
      addTearDown(state.dispose);
      final signIn = Completer<http.Response>();
      final names = <String>[];
      await http.runWithClient(
        () async {
          final account = state.prepareStorePurchase();
          await Future<void>.delayed(Duration.zero);
          state.updateProfile(name: 'Ibsam');
          signIn.complete(
            http.Response(
              jsonEncode({
                'token': 'new',
                'player': {'id': 'new_id', 'displayName': 'Guest'},
              }),
              201,
            ),
          );
          expect(await account, 'new_id');
          await Future<void>.delayed(Duration.zero);
        },
        () => MockClient((request) async {
          if (request.url.path.endsWith('/guest')) {
            names.add(jsonDecode(request.body)['displayName'] as String);
            return signIn.future;
          }
          return http.Response(jsonEncode({'playerId': 'new_id'}), 200);
        }),
      );
      expect(names, ['Guest']);
      expect(state.displayName, 'Ibsam');
      final reloaded = await _load(prefs);
      expect(reloaded.displayName, 'Ibsam');
      expect(reloaded.isGuest, isFalse);
    },
  );

  test(
    'App Store recovery does not inherit the previous profile name',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      const channel = MethodChannel('ludo_rush/app');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => {
          'environment': 'Production',
          'signedAppTransaction': 'mock',
        },
      );
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        messenger.setMockMethodCallHandler(channel, null);
      });
      final state = AppState(PrefsService())
        ..playerId = 'first'
        ..authToken = 'session'
        ..displayName = 'First user';
      addTearDown(state.dispose);
      final id = await http.runWithClient(
        state.prepareStorePurchase,
        () => MockClient((request) async {
          if (request.url.path.endsWith('/app-store')) {
            return http.Response(
              jsonEncode({
                'token': 'recovered',
                'player': {'id': 'restored', 'displayName': 'Ibsam', 'age': 30},
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'playerId': 'restored'}), 200);
        }),
      );
      expect(id, 'restored');
      expect(state.displayName, 'Ibsam');
      expect(state.isGuest, isFalse);
    },
  );
}
