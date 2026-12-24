import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import '../l10n/ludo_strings.dart';
import '../services/sound_service.dart';
import '../theme/app_theme.dart';
import 'dice_widget.dart';

part 'lesson_board.dart';

/// Scripted practice only. No account, match, reward or clock is created.
Future<void> showPlayLesson(BuildContext context) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => const _PlayLesson(),
);

enum _Round {
  entry(
    6,
    'Roll a six to bring a blue token out of the yard.',
    'Choose the blue token that can land safely on the blue star.',
    'Six steps leave this token exposed. Try the token in the blue yard.',
  ),
  capture(
    3,
    'Safe! A six gives you another roll. Look for a capture.',
    'Which blue token can capture Red in three steps?',
    'That star is safe, but it misses Red. Try the other token.',
  ),
  safety(
    3,
    'New position. Red is on a safe star. Roll to join it.',
    'Get to safety. Which blue token can land on the star?',
    'This path ends on an open square. Try the other token.',
  ),
  home(
    2,
    'In the home lane, you need an exact roll to finish.',
    'Which blue token is exactly two steps from the flag?',
    'Only one step left here. A two overshoots. Try the other token.',
  );

  const _Round(this.die, this.prompt, this.question, this.hint);
  final int die;
  final String prompt;
  final String question;
  final String hint;

  int get chapter => switch (this) {
    entry => 0,
    capture || safety => 1,
    home => 2,
  };
}

enum _Phase { ready, rolling, choose, moving, done }

class _PlayLesson extends StatefulWidget {
  const _PlayLesson();
  @override
  State<_PlayLesson> createState() => _PlayLessonState();
}

class _PlayLessonState extends State<_PlayLesson>
    with SingleTickerProviderStateMixin {
  final _die = GlobalKey<DiceWidgetState>();
  late final _flight = AnimationController(vsync: this);
  _Round _round = _Round.entry;
  _Phase _phase = _Phase.ready;
  bool _wrong = false;

  @override
  void dispose() {
    _flight.dispose();
    super.dispose();
  }

  bool get _complete => _round == _Round.home && _phase == _Phase.done;

  void _start(_Round round) {
    setState(() {
      _round = round;
      _phase = _Phase.ready;
      _wrong = false;
    });
  }

  Future<void> _act({bool correct = true}) async {
    final rolling = _phase == _Phase.ready;
    if (!rolling && _phase != _Phase.choose) return;
    if (!correct) {
      SoundService.tap();
      setState(() => _wrong = true);
      return;
    }
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (rolling) {
      SoundService.roll();
      _die.currentState?.startRoll(_round.die, () {});
    } else {
      SoundService.move();
    }
    setState(() {
      _wrong = false;
      _phase = rolling ? _Phase.rolling : _Phase.moving;
    });
    if (!reduced) {
      _flight.duration = Duration(milliseconds: rolling ? 520 : 550);
      try {
        await _flight.forward(from: 0).orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    if (rolling) {
      _die.currentState?.setValue(_round.die);
      setState(() => _phase = _Phase.choose);
    } else if (_round == _Round.entry) {
      _start(_Round.capture);
    } else {
      SoundService.success();
      setState(() => _phase = _Phase.done);
    }
  }

  String get _message {
    if (_wrong) return _round.hint;
    if (_phase == _Phase.done) {
      return switch (_round) {
        _Round.capture =>
          'Captured! Red returns to the yard. You get a bonus turn.',
        _Round.safety =>
          'Safe! Both tokens can share a star. Neither gets captured.',
        _Round.home => 'Home! Finish all four tokens to win a classic match.',
        _Round.entry => _round.prompt,
      };
    }
    return _phase == _Phase.ready || _phase == _Phase.rolling
        ? _round.prompt
        : _round.question;
  }

  @override
  Widget build(BuildContext context) {
    final small = MediaQuery.sizeOf(context).height < 680;
    final gap = SizedBox(height: small ? 8 : 13);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      constraints: const BoxConstraints(maxWidth: 400),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      backgroundColor: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: const Color(0xFFFFD771), width: 1.6),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff502471), Color(0xff241239), Color(0xff1b0d31)],
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black54,
              blurRadius: 32,
              offset: Offset(0, 12),
            ),
          ],
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(14, small ? 12 : 18, 14, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _complete
                          ? Icons.emoji_events_rounded
                          : Icons.school_rounded,
                      color: goldColor,
                      size: 25,
                    ),
                    const SizedBox(width: 8),
                    const LocalizedText(
                      'Your first Ludo match',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              gap,
              _Progress(round: _round, completed: _complete),
              gap,
              _LessonBoard(
                round: _round,
                phase: _phase,
                wrong: _wrong,
                motion: _flight,
                onChoice: (correct) => _act(correct: correct),
              ),
              gap,
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 60),
                child: Center(
                  child: Semantics(
                    liveRegion: true,
                    child: LocalizedText(
                      _message,
                      key: _wrong ? const Key('lesson-hint') : null,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: small ? 15 : 16,
                        height: 1.22,
                        fontWeight: FontWeight.w700,
                        color: _wrong
                            ? const Color(0xFFFFC27B)
                            : _phase == _Phase.done
                            ? const Color(0xFF91F8D1)
                            : Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              gap,
              _action(),
              if (_complete)
                TextButton.icon(
                  key: const Key('lesson-replay'),
                  onPressed: () => _start(_Round.entry),
                  icon: const Icon(Icons.replay_rounded),
                  label: const LocalizedText('Replay'),
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                )
              else
                TextButton.icon(
                  key: const Key('lesson-skip'),
                  onPressed: () => Navigator.pop(context),
                  style: TextButton.styleFrom(foregroundColor: Colors.white70),
                  icon: Tooltip(
                    message: LudoStringsScope.translate(
                      context,
                      'Skip practice',
                    ),
                    child: const Icon(Icons.skip_next_rounded, size: 20),
                  ),
                  label: const LocalizedText('Let’s play'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _action() {
    final primary = FilledButton.styleFrom(
      minimumSize: const Size(0, 52),
      backgroundColor: const Color(0xFFFFD454),
      foregroundColor: bgDeep,
      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w900,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );
    if (_phase == _Phase.done) {
      if (_complete) {
        return SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: primary,
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const LocalizedText('Let’s play'),
          ),
        );
      }
      return Row(
        children: [
          if (_round == _Round.capture) ...[
            Expanded(
              child: OutlinedButton(
                key: const Key('lesson-safety'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 52),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  side: const BorderSide(color: Color(0xFFCAADFF)),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () => _start(_Round.safety),
                child: const LocalizedText('Try safety'),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: FilledButton(
              style: primary,
              onPressed: () => _start(_Round.home),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: LocalizedText('Try finishing'),
              ),
            ),
          ),
        ],
      );
    }
    if (_wrong) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          key: const Key('lesson-retry'),
          style: primary,
          onPressed: () => setState(() => _wrong = false),
          icon: const Icon(Icons.refresh_rounded),
          label: const LocalizedText('Try again'),
        ),
      );
    }
    final ready = _phase == _Phase.ready;
    final revealing = _phase == _Phase.rolling;
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        key: const Key('lesson-roll'),
        style: primary.copyWith(
          backgroundColor: WidgetStatePropertyAll(
            ready ? const Color(0xFFFFD454) : const Color(0xFF432760),
          ),
          foregroundColor: WidgetStatePropertyAll(
            ready ? bgDeep : Colors.white,
          ),
        ),
        onPressed: ready ? _act : null,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            DiceWidget(
              key: _die,
              value: ready
                  ? 0
                  : revealing
                  ? null
                  : _round.die,
              size: 54,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: LocalizedText(
                ready
                    ? 'Roll'
                    : revealing
                    ? 'Rolling'
                    : 'Rolled ${_round.die}',
                textAlign: TextAlign.center,
              ),
            ),
            if (ready || _phase == _Phase.choose) ...[
              const SizedBox(width: 12),
              const Icon(Icons.touch_app_rounded, size: 22),
            ],
          ],
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  final _Round round;
  int get chapter => round.chapter;
  final bool completed;
  const _Progress({required this.round, required this.completed});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, name) in [
        'Enter',
        round == _Round.safety ? 'Safety' : 'Capture',
        'Finish',
      ].indexed)
        Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 2),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
            decoration: BoxDecoration(
              color: completed || i < chapter
                  ? const Color(0xFF22635E)
                  : i == chapter
                  ? const Color(0xFFFFD454)
                  : Colors.white12,
              borderRadius: BorderRadius.circular(9),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (completed || i < chapter)
                    const Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: Colors.white,
                    )
                  else
                    Text(
                      '${i + 1}',
                      style: TextStyle(
                        color: i == chapter ? bgDeep : Colors.white70,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  const SizedBox(width: 4),
                  LocalizedText(
                    name,
                    style: TextStyle(
                      color: i == chapter && !completed ? bgDeep : Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}
