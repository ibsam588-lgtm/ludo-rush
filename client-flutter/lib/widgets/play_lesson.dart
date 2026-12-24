import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';
import '../services/sound_service.dart';
import '../theme/app_theme.dart';

/// A practice position only. No dice or moves are sent to a real match.
Future<void> showPlayLesson(BuildContext context) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => const _PlayLesson(),
);

class _PlayLesson extends StatefulWidget {
  const _PlayLesson();
  @override
  State<_PlayLesson> createState() => _PlayLessonState();
}

class _PlayLessonState extends State<_PlayLesson> {
  int step = 0;
  static const instructions = [
    'Tap the die to practice leaving the yard.',
    'A six unlocks your blue token. Tap it to enter on the safe star.',
    'A six earns another roll. Roll again to reach the red token.',
    'Tap blue to move three spaces. Red is off the safe stars and can be captured.',
    'Captured! Red returns to the yard and you earn a bonus turn.',
    'Now try the home lane. You need an exact roll to finish.',
    'Two spaces left. Tap blue to finish.',
    'Home! Finish every token to win a classic match.',
  ];
  void next() {
    if (step == 6 || step == 3) {
      SoundService.success();
    } else if ([0, 2, 5].contains(step)) {
      SoundService.roll();
    } else {
      SoundService.move();
    }
    setState(() => step++);
  }

  @override
  Widget build(BuildContext context) {
    final finish = step >= 5;
    final choose = step == 1 || step == 3 || step == 6;
    final rolling = step == 0 || step == 2 || step == 5;
    final position = const [0, 0, 1, 1, 4, 2, 2, 4][step];
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 350);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: const Color(0xff281044),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: goldColor, width: 2),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const LocalizedText(
              'Your first Ludo match',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w900,
                color: goldColor,
              ),
            ),
            const SizedBox(height: 5),
            const LocalizedText(
              'Practice rolls • No stakes',
              style: TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 14),
            LinearProgressIndicator(
              value: (step + 1) / 8,
              color: goldColor,
              backgroundColor: Colors.white12,
            ),
            const SizedBox(height: 18),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 75),
              child: Center(
                child: LocalizedText(
                  instructions[step],
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 66,
              child: LayoutBuilder(
                builder: (context, box) {
                  final cell = box.maxWidth / 5;
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      Row(
                        children: [
                          for (int i = 0; i < 5; i++)
                            Expanded(
                              child: Container(
                                margin: const EdgeInsets.all(1),
                                height: 49,
                                decoration: BoxDecoration(
                                  color: finish
                                      ? const Color(0xff2967c7)
                                      : i == 0
                                      ? const Color(0xff204791)
                                      : const Color(0xfff6e5c0),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(
                                  finish && i == 4
                                      ? Icons.flag_rounded
                                      : !finish && i == 1
                                      ? Icons.star_rounded
                                      : i == 0
                                      ? Icons.home_rounded
                                      : Icons.chevron_right_rounded,
                                  color: finish || i == 0
                                      ? Colors.white70
                                      : i == 1
                                      ? Colors.orangeAccent
                                      : Colors.black26,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (!finish)
                        AnimatedPositioned(
                          duration: duration,
                          curve: Curves.easeInOut,
                          left: (step < 4 ? 4 : 0) * cell,
                          width: cell,
                          top: 11,
                          child: Image.asset(
                            'assets/images/rush/rush_goti_red_mobile_v1.png',
                            height: 40,
                          ),
                        ),
                      AnimatedPositioned(
                        duration: duration,
                        curve: Curves.easeOutBack,
                        left: position * cell,
                        width: cell,
                        top: 6,
                        height: 54,
                        child: Semantics(
                          label: 'Blue token',
                          button: true,
                          enabled: choose,
                          child: GestureDetector(
                            key: const Key('lesson-piece'),
                            behavior: HitTestBehavior.opaque,
                            onTap: choose ? next : null,
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                                border: Border.all(
                                  color: choose ? goldColor : Colors.white,
                                  width: 3,
                                ),
                                boxShadow: [
                                  if (choose)
                                    const BoxShadow(
                                      color: goldColor,
                                      blurRadius: 14,
                                    ),
                                ],
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: Image.asset(
                                  'assets/images/rush/rush_goti_blue_mobile_v1.png',
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 18),
            if (rolling || choose)
              FilledButton.icon(
                key: const Key('lesson-roll'),
                onPressed: rolling ? next : null,
                style: FilledButton.styleFrom(
                  backgroundColor: goldColor,
                  foregroundColor: bgDeep,
                  disabledBackgroundColor: Colors.white12,
                  disabledForegroundColor: Colors.white,
                  minimumSize: const Size(148, 52),
                ),
                icon: Icon(
                  rolling ? Icons.casino_rounded : Icons.touch_app_rounded,
                ),
                label: LocalizedText(
                  rolling
                      ? 'Roll'
                      : 'Rolled ${step == 1
                            ? 6
                            : step == 3
                            ? 3
                            : 2}',
                ),
              ),
            if (step == 4)
              FilledButton(
                onPressed: next,
                child: const LocalizedText('Try finishing'),
              ),
            if (step == 7)
              const Icon(
                Icons.emoji_events_rounded,
                color: goldColor,
                size: 54,
              ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.pop(context),
              style: TextButton.styleFrom(
                foregroundColor: step == 7 ? goldColor : Colors.white70,
              ),
              child: const LocalizedText('Let’s play'),
            ),
          ],
        ),
      ),
    );
  }
}
