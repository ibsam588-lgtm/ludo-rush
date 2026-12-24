import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rush/models/game_snapshot.dart';
import 'package:ludo_rush/screens/home_screen.dart';
import 'package:ludo_rush/screens/results_screen.dart';
import 'package:ludo_rush/services/prefs_service.dart';
import 'package:ludo_rush/services/room_link.dart';
import 'package:ludo_rush/state/app_state.dart';
import 'package:provider/provider.dart';

class _TableState extends AppState {
  _TableState() : super(PrefsService()) {
    playerId = 'me';
    updateCheckComplete = true;
    startChoiceSeen = true;
  }

  bool closed = false;
  @override
  void dispose() {
    closed = true;
    super.dispose();
  }

  final joins = <String>[];
  final actions = <String>[];
  bool incoming = false;
  bool cup = false;
  bool ready = false;
  String? socket;

  @override
  bool get isCupMatch => cup;

  @override
  String publicSeatName(SeatState seat) =>
      cup && seat.isBot ? 'Rival' : super.publicSeatName(seat);

  @override
  Future<void> refreshSocial({bool notify = true}) async {}

  @override
  Future<void> joinRoomLink(String code) async => joins.add(code);

  @override
  void openReservedTable(Map<String, dynamic> result) {
    socket = result['socketUrl'] as String;
  }

  @override
  Future<Map<String, dynamic>> tableRequest(
    String path,
    Map<String, dynamic> data,
  ) async {
    actions.add("$path/${data['state'] ?? data['action']}");
    if (path == 'presence') {
      return {
        'friends': [
          {'id': 'rival', 'state': 'available'},
        ],
        if (incoming) 'invite': {'id': 'c1', 'senderName': 'Rival'},
      };
    }
    if (data['action'] == 'accept' || ready) {
      return {
        'status': 'matched',
        'socketUrl': '/api/v1/rooms/new/socket',
        'mode': 'classic_2p',
      };
    }
    if (path == 'rematch') {
      expect(data['matchId'], 'old');
      return {'status': 'waiting', 'confirmed': 1, 'required': 2};
    }
    return {'status': 'waiting', 'challengeId': 'c1'};
  }
}

GameSnapshot finished({bool bot = false}) => GameSnapshot.fromJson({
  'status': 'finished',
  'roomId': 'old',
  'mode': AppState.quickLudoMode,
  'seats': [
    {'playerId': 'me', 'seat': 0},
    {'playerId': bot ? 'local_bot_1' : 'rival', 'seat': 1, 'isBot': bot},
  ],
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  Future<void> open(
    WidgetTester tester,
    _TableState state, {
    bool results = false,
  }) async {
    addTearDown(() {
      if (!state.closed) state.dispose();
    });
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          navigatorKey: state.navigatorKey,
          navigatorObservers: [state.tables],
          scaffoldMessengerKey: state.scaffoldMessengerKey,
          home: results
              ? const ResultsScreen()
              : const Scaffold(body: Text('Lobby')),
          routes: {'/game': (_) => const Scaffold(body: Text('Playing'))},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1000));
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final button = find.text(label);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 410));
  }

  test(
    'parsing requires the app scheme, host, environment and six ASCII characters',
    () {
      expect(RoomLink.parse('ludocheer://join/live/000abc')?.code, '000ABC');
      expect(RoomLink.parse('ludocheer://join/beta/112233')?.beta, isTrue);
      for (final invalid in [
        'https://join/live/001234',
        'ludocheer://join/live/001234?server=other',
        'ludocheer://fake/live/001234',
        'ludocheer://join/live/00001',
        'ludocheer://join/live/1234567',
        'ludocheer://join/other/000001',
        'ludocheer://join/live/12%234',
        'ludocheer://join/live/001234/extra',
      ]) {
        expect(RoomLink.parse(invalid), isNull);
      }
    },
  );

  testWidgets(
    'cold and warm links join once, keeping environments and active games safe',
    (tester) async {
      String? pending = 'ludocheer://join/live/000111';
      messenger.setMockMethodCallHandler(RoomLinkInbox.channel, (call) async {
        final current = pending;
        pending = null;
        return current;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(RoomLinkInbox.channel, null),
      );
      final state = _TableState();
      state.tables.start();
      await open(tester, state);
      expect(state.joins, ['000111']);

      Future<void> push(String? link) async {
        pending = link;
        await messenger.handlePlatformMessage(
          RoomLinkInbox.channel.name,
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('inviteAvailable'),
          ),
          (_) {},
        );
        await tester.pump();
      }

      await push(null);
      await push('ludocheer://join/beta/112233');
      expect(find.textContaining('TestFlight'), findsOneWidget);
      await push('ludocheer://join/live/222111');
      state.connecting = true;
      await push('ludocheer://join/live/333111');
      expect(state.joins, ['000111', '222111']);
      await tester.pumpWidget(const SizedBox.shrink());
      state.tables.dispose();
    },
  );

  testWidgets('friend presence, explicit acceptance and background status', (
    tester,
  ) async {
    final state = _TableState()
      ..authToken = 'local'
      ..friends = const [
        SocialPlayer(id: 'rival', displayName: 'Rival', rating: 1000),
      ]
      ..incoming = true;
    await open(tester, state);
    state.tables.start();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 410));
    expect(state.friendPresence['rival'], 'available');
    expect(state.socket, isNull);
    await tap(tester, 'Accept');
    await tester.pump(const Duration(milliseconds: 410));
    expect(state.actions, contains('challenge/accept'));
    expect(state.socket, '/api/v1/rooms/new/socket');
    state.tables.lifecycle(AppLifecycleState.paused);
    await tester.pump();
    expect(state.actions.last, 'presence/offline');
    await tester.pumpWidget(const SizedBox.shrink());
    state.tables.dispose();
  });

  testWidgets(
    'Friends tab challenges only available opponents on small phones',
    (tester) async {
      final state = _TableState()
        ..friends = const [
          SocialPlayer(id: 'rival', displayName: 'Rival', rating: 1000),
          SocialPlayer(id: 'busy', displayName: 'Busy rival', rating: 1100),
          SocialPlayer(id: 'away', displayName: 'Away', rating: 1200),
        ]
        ..friendPresence = {'rival': 'available', 'busy': 'online'};
      addTearDown(state.dispose);
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            navigatorKey: state.navigatorKey,
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 450));
      await tap(tester, 'Friends');
      expect(find.text('Online and available'), findsOneWidget);
      expect(find.text('Online and busy'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('Challenge'), findsOneWidget);
      await tap(tester, 'Challenge');
      expect(state.actions, ['challenge/send']);
      await tap(tester, 'Cancel');
      expect(state.actions.last, 'challenge/cancel');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('cancelled challenge stops polling', (tester) async {
    final state = _TableState();
    await open(tester, state);
    final pending = state.tables.challenge(
      tester.element(find.text('Lobby')),
      'rival',
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 410));
    await tap(tester, 'Cancel');
    await pending;
    await tester.pump(const Duration(seconds: 3));
    expect(state.actions, ['challenge/send', 'challenge/cancel']);
    expect(state.socket, isNull);
  });

  testWidgets('online results wait for all votes and open the reserved room', (
    tester,
  ) async {
    final state = _TableState()..lastSnapshot = finished();
    await open(tester, state, results: true);
    await tap(tester, 'Rematch');
    expect(find.text('1 / 2'), findsOneWidget);
    expect(state.socket, isNull);
    state.ready = true;
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 410));
    expect(state.actions, ['rematch/join', 'rematch/poll']);
    expect(state.socket, '/api/v1/rooms/new/socket');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'bot rematch immediately restores mode, opponent, fresh clock and pieces',
    (tester) async {
      final state = _TableState()
        ..currentMatchIsBot = true
        ..lastSnapshot = finished(bot: true);
      await open(tester, state, results: true);
      await tap(tester, 'Rematch');
      final next = state.lastSnapshot!;
      expect(next.mode, AppState.quickLudoMode);
      expect(next.status, 'playing');
      expect(next.seats.map((s) => s.playerId), ['me', 'local_bot_1']);
      expect(next.pieces.length, 4);
      expect(next.matchDeadlineAt, greaterThan(next.turnStartedAt));
      expect(next.roomId, isNot('old'));
      expect(state.actions, isEmpty);
      expect(find.text('Playing'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    },
  );

  testWidgets('cup results offer the bracket and lobby instead of a rematch', (
    tester,
  ) async {
    final state = _TableState()
      ..cup = true
      ..lastSnapshot = finished(bot: true);
    await open(tester, state, results: true);
    expect(find.text('Cup bracket'), findsOneWidget);
    expect(find.text('Back to Lobby'), findsOneWidget);
    expect(find.text('Rematch'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
