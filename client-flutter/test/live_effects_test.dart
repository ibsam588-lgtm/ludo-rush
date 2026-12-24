import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rush/data/table_reactions.dart';
import 'package:ludo_rush/data/token_style.dart';
import 'package:ludo_rush/models/game_snapshot.dart';
import 'package:ludo_rush/screens/game_screen.dart';
import 'package:ludo_rush/screens/shop_screen.dart';
import 'package:ludo_rush/services/prefs_service.dart';
import 'package:ludo_rush/state/app_state.dart';
import 'package:ludo_rush/widgets/board_cheer.dart';
import 'package:ludo_rush/widgets/board_motion.dart';
import 'package:ludo_rush/widgets/dice_widget.dart';
import 'package:ludo_rush/widgets/ludo_board.dart';
import 'package:ludo_rush/widgets/snakes_ladders_board.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

GameSnapshot _table(
  int progress, {
  int other = 2,
  String mode = 'classic_2p',
}) => GameSnapshot.fromJson({
  'mode': mode,
  'status': 'playing',
  'roomId': 'one',
  'currentTurnSeat': 0,
  'seats': [
    {'seat': 0, 'playerId': 'alex', 'displayName': 'Alex'},
    {'seat': 1, 'playerId': 'maya', 'displayName': 'Maya'},
  ],
  'pieces': [
    {
      'seat': 0,
      'pieceId': 'a',
      'state': progress >= 57 ? 'finished' : 'track',
      'progress': progress,
    },
    {
      'seat': 1,
      'pieceId': 'b',
      'state': other < 0 ? 'yard' : 'track',
      'progress': other,
    },
  ],
});

class _TableState extends AppState {
  _TableState([PrefsService? service]) : super(service ?? PrefsService()) {
    gameTutorialSeen = true;
    playerId = 'alex';
    lastSnapshot = _table(12);
  }
  final sent = <String>[];

  @override
  void sendReaction(String text, {bool isEmoji = true}) {
    expect(isEmoji, isTrue);
    sent.add(text);
  }

  void update(GameSnapshot snapshot) {
    lastSnapshot = snapshot;
    notifyListeners();
  }

  void roll(String actor, int value) {
    lastRollPlayerId = actor;
    lastRollValue = value;
    lastRollSequence++;
    notifyListeners();
  }

  void receive(String actor, TableCheer cheer) {
    lastReactionText = cheer.emoji;
    lastReactionPlayerId = actor;
    lastReactionIsEmoji = true;
    reactionSequence++;
    notifyListeners();
  }
}

Widget _app(
  _TableState state, {
  Widget screen = const GameScreen(),
  bool reduced = false,
}) => ChangeNotifierProvider<AppState>.value(
  value: state,
  child: MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: screen,
    ),
  ),
);

void main() {
  testWidgets('capture waits for contact, then arcs to the yard', (
    tester,
  ) async {
    final motion = BoardMotion(tester);
    addTearDown(motion.dispose);
    motion.update(_table(12), _table(15, other: -1), animate: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(motion.sample('a')?.leg.to, 15);
    expect(motion.sample('b')?.t, 0);
    await tester.pump(const Duration(milliseconds: 230));
    expect(motion.sample('a'), isNull);
    final victim = motion.sample('b')!;
    expect(victim.leg.kind, TravelKind.capture);
    expect(victim.t, closeTo(.5, .01));
    expect(victim.lift, greaterThan(1.4));
    await tester.pump(const Duration(milliseconds: 215));
    expect(motion.isMoving, isFalse);
  });

  testWidgets(
    'a replacement roll cancels the old landing and keeps the authoritative result',
    (tester) async {
      final key = GlobalKey<DiceWidgetState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: DiceWidget(key: key, value: 3, skin: 'cosmic'),
          ),
        ),
      );
      final landed = <int>[];
      final dice = key.currentState!;
      dice.startRoll(1, () => landed.add(1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      dice.startRoll(5, () => landed.add(5));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 505));
      expect(landed, isEmpty);
      await tester.pump(const Duration(milliseconds: 160));
      expect(landed, [5]);
      expect(dice.displayValue, 5);
    },
  );

  testWidgets(
    'knockout and home cheers are offered, never sent automatically',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final state = _TableState();
      addTearDown(state.dispose);
      await tester.pumpWidget(_app(state));
      state.update(_table(15, other: -1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 420));
      expect(state.sent, isEmpty);
      await tester.tap(find.byKey(const ValueKey(TableCheer.knockout)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 340));
      expect(state.sent, [TableCheer.knockout.emoji]);
      expect(tester.widget<BoardCheer>(find.byType(BoardCheer)).sender, 'Alex');
      expect(find.byKey(const ValueKey(TableCheer.knockout)), findsNothing);
      state.update(_table(57, other: -1));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey(TableCheer.home)), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      expect(find.byType(BoardCheer), findsNothing);
      expect(find.byKey(const ValueKey(TableCheer.home)), findsNothing);
      expect(state.sent, hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('a six streak belongs to one player and begins on landing', (
    tester,
  ) async {
    final state = _TableState();
    addTearDown(state.dispose);
    await tester.pumpWidget(_app(state));
    final streak = find.byKey(const ValueKey(TableCheer.streak));
    for (final id in ['alex', 'maya', 'maya']) {
      state.roll(id, 6);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(streak, findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(streak, findsOneWidget);
    await tester.tap(streak);
    expect(state.sent, [TableCheer.streak.emoji]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'picker sends animated emoji and remote cheers respect reduced motion',
    (tester) async {
      final state = _TableState();
      addTearDown(state.dispose);
      await tester.pumpWidget(_app(state, reduced: true));
      await tester.tap(find.byTooltip('Emoji'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      for (final cheer in TableCheer.alwaysAvailable) {
        expect(find.text(cheer.label), findsOneWidget);
      }
      await tester.tap(find.text('Tease'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(state.sent, [TableCheer.tease.emoji]);
      state.receive('maya', TableCheer.congratulate);
      await tester.pump();
      await tester.pump();
      expect(tester.widget<BoardCheer>(find.byType(BoardCheer)).sender, 'Maya');
      expect(find.text(TableCheer.congratulate.spark), findsNothing);
      expect(find.text(TableCheer.congratulate.emoji), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'shop selection persists and reaches Ludo and Snakes without spending points',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PrefsService();
      await prefs.init();
      final state = _TableState(prefs);
      addTearDown(state.dispose);
      final balance = state.coins;
      await tester.pumpWidget(_app(state, screen: const ShopScreen()));
      await tester.tap(find.byKey(const ValueKey('shop-category-Ludo')));
      await tester.pump();
      for (final style in TokenStyle.values) {
        await tester.tap(find.byKey(ValueKey('token-${style.name}')));
        await tester.pump();
        expect(TokenStyle.fromPreference(prefs.tokenStyle), style);
        expect(state.coins, balance);
      }
      expect(TokenStyle.fromPreference('obsolete-style'), TokenStyle.classic);
      await tester.pumpWidget(_app(state));
      expect(
        tester.widget<LudoBoard>(find.byType(LudoBoard)).tokenStyle,
        TokenStyle.gem,
      );
      state.update(_table(4, mode: 'snakes_ladders'));
      await tester.pump();
      expect(
        tester
            .widget<SnakesLaddersBoard>(find.byType(SnakesLaddersBoard))
            .tokenStyle,
        TokenStyle.gem,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
