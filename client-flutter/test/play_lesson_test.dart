import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo_rush/theme/app_theme.dart';
import 'package:ludo_rush/widgets/dice_widget.dart';
import 'package:ludo_rush/widgets/play_lesson.dart';

Finder _target(String name) => find.byKey(Key('lesson-$name'));

Future<void> _tap(WidgetTester tester, String name) async {
  final target = _target(name);
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _open(
  WidgetTester tester, {
  bool reduced = false,
  Size size = const Size(320, 568),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showPlayLesson(context),
            child: const Text('Practice'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Practice'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'a decision requires a roll, and retry preserves both position and die',
    (tester) async {
      await _open(tester);
      final start = tester.getCenter(_target('piece'));
      await _tap(tester, 'piece');
      expect(find.text('Roll'), findsOneWidget);
      await tester.tap(_target('roll'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));
      expect(find.text('Rolling'), findsOneWidget);
      await tester.tap(_target('piece'));
      await tester.pumpAndSettle();
      expect(find.text('Rolled 6'), findsOneWidget);
      await _tap(tester, 'other-piece');
      expect(find.textContaining('exposed'), findsOneWidget);
      expect(tester.getCenter(_target('piece')).dx, start.dx);
      await _tap(tester, 'retry');
      expect(
        tester.state<DiceWidgetState>(find.byType(DiceWidget)).displayValue,
        6,
      );
      expect(_target('hint'), findsNothing);
      await tester.tap(_target('piece'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 275));
      final moving = tester.getCenter(_target('piece'));
      expect(moving.dx, lessThan(start.dx));
      await tester.pumpAndSettle();
      expect(tester.getCenter(_target('piece')).dx, lessThan(moving.dx));
      expect(find.textContaining('another roll'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'choose between capture and safety, share the star, finish exactly and replay',
    (tester) async {
      await _open(tester, size: const Size(390, 844));
      await _tap(tester, 'roll');
      await _tap(tester, 'piece');
      await _tap(tester, 'roll');
      await _tap(tester, 'other-piece');
      expect(find.textContaining('misses Red'), findsOneWidget);
      await _tap(tester, 'piece');
      expect(find.textContaining('bonus turn'), findsOneWidget);
      await _tap(tester, 'safety');
      await _tap(tester, 'roll');
      await _tap(tester, 'other-piece');
      expect(find.textContaining('open square'), findsOneWidget);
      await _tap(tester, 'piece');
      expect(find.textContaining('share a star'), findsOneWidget);
      await tester.tap(find.text('Try finishing'));
      await tester.pumpAndSettle();
      await _tap(tester, 'roll');
      await _tap(tester, 'other-piece');
      expect(find.textContaining('overshoots'), findsOneWidget);
      await _tap(tester, 'piece');
      expect(find.textContaining('Home!'), findsOneWidget);
      await _tap(tester, 'replay');
      expect(find.text('Roll'), findsOneWidget);
      expect(find.textContaining('out of the yard'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion reveals the die immediately and a skip never starts play',
    (tester) async {
      await _open(tester, reduced: true);
      await tester.tap(_target('roll'));
      await tester.pump();
      expect(find.text('Rolled 6'), findsOneWidget);
      await tester.tap(_target('piece'));
      await tester.pump();
      expect(find.text('Roll'), findsOneWidget);
      await _tap(tester, 'skip');
      expect(find.byType(Dialog), findsNothing);
    },
  );

  testWidgets(
    'closing during a throw cancels the flight and any late updates',
    (tester) async {
      await _open(tester);
      await tester.tap(_target('roll'));
      await tester.pump();
      await _tap(tester, 'skip');
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
