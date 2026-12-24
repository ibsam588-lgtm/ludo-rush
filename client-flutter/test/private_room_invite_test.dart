import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rush/models/game_snapshot.dart';
import 'package:ludo_rush/screens/game_screen.dart';
import 'package:ludo_rush/screens/home_screen.dart';
import 'package:ludo_rush/services/prefs_service.dart';
import 'package:ludo_rush/state/app_state.dart';
import 'package:ludo_rush/widgets/private_room_invite.dart';
import 'package:provider/provider.dart';

class _RoomState extends AppState {
  _RoomState({this.beta = false}) : super(PrefsService());

  final bool beta;
  @override
  bool get privateRoomsUseBeta => beta;

  String? joined;
  String? watched;
  String? created;

  @override
  Future<void> joinPrivateRoom(String code) async => joined = code;

  @override
  Future<void> watchPrivateRoom(String code) async => watched = code;

  @override
  Future<void> createPrivateRoom(String mode) async => created = mode;
}

void main() {
  const channel = MethodChannel('ludo_rush/app');
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> copied;
  late List<String> shared;
  late bool canShare;

  setUp(() {
    copied = [];
    shared = [];
    canShare = true;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData')
        copied.add(call.arguments['text'] as String);
      return null;
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'shareText')
        shared.add(call.arguments['text'] as String);
      return canShare;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> open(WidgetTester tester, AppState state, Widget screen) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: MaterialApp(home: screen),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  for (final beta in [false, true]) {
    testWidgets(
      'private waiting room copies and shares only on tap (beta $beta)',
      (tester) async {
        final state = _RoomState(beta: beta)
          ..playerId = 'host'
          ..privateInviteCode = '001234'
          ..lastSnapshot = GameSnapshot.fromJson({
            'status': 'waiting',
            'seats': [
              {'seat': 0, 'playerId': 'host'},
            ],
          });
        await open(tester, state, const GameScreen());
        expect(find.text('Code 001234'), findsOneWidget);
        expect(shared, isEmpty);
        expect(copied, isEmpty);
        await tester.tap(find.text('Copy code'));
        await tester.pump();
        expect(copied, ['001234']);
        expect(find.text('Code copied'), findsOneWidget);
        await tester.tap(find.text('Share'));
        await tester.pump();
        expect(privateRoomCode(shared.single), '001234');
        expect(shared.single, contains('Join Code'));
        expect(shared.single.contains('TestFlight'), beta);
        expect(
          shared.single,
          contains(
            beta
                ? 'ludocheer://join/beta/001234'
                : 'ludocheer://join/live/001234',
          ),
        );
        expect(privateRoomCode(shared.single, beta: !beta), isNull);
        expect(copied, ['001234']);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'unsupported share does not put the private invite on the clipboard',
    (tester) async {
      canShare = false;
      final state = _RoomState()..privateInviteCode = 'ABC123';
      await open(tester, state, const GameScreen());
      await tester.tap(find.text('Share'));
      await tester.pump();
      expect(copied, isEmpty);
      expect(find.textContaining('Sharing is unavailable'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('public games have no invite controls', (tester) async {
    final state = _RoomState()
      ..lastSnapshot = GameSnapshot.fromJson({'status': 'waiting'});
    await open(tester, state, const GameScreen());
    expect(find.byType(PrivateRoomInvite), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'the private sheet creates a code, accepts a pasted invite and validates typed codes',
    (tester) async {
      final state = _RoomState()..startChoiceSeen = true;
      await open(tester, state, const HomeScreen());

      Future<void> tap(String label) async {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
      }

      await tap('Private');
      await tap('Create Code');
      expect(state.created, 'classic_2p');
      await tap('Private');
      await tap('Quick (2)');
      await tap('Create Code');
      expect(state.created, AppState.quickLudoMode);
      await tap('Private');
      await tap('Teams (2 vs 2)');
      await tap('Create Code');
      expect(state.created, AppState.teamLudoMode);
      await tap('Private');
      final field = find.byType(TextField);
      await tester.enterText(field, '12345');
      await tap('Join Code');
      expect(find.text('Enter the full six-character code.'), findsOneWidget);
      expect(state.joined, isNull);
      await tester.enterText(
        field,
        '001234 — Join me in Ludo Cheer! Open Private, paste the invite and tap Join Code.',
      );
      await tester.pump();
      expect(find.text('001234'), findsOneWidget);
      await tap('Join Code');
      expect(state.joined, '001234');
      await tap('Private');
      await tester.enterText(field, 'abc234');
      await tap('Watch Code');
      expect(state.watched, 'ABC234');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
