import 'package:flutter/material.dart';
import '../models/ludo_landing.dart';
import '../l10n/localized_text.dart';

extension LandingColor on LandingKind {
  Color get color => switch (this) {
    LandingKind.move => const Color(0xff87d9ff),
    LandingKind.capture => const Color(0xffff9d86),
    LandingKind.safe => const Color(0xff69efc2),
    LandingKind.finish => const Color(0xffffdb56),
  };
}

class LudoMoveChoices extends StatelessWidget {
  final List<LudoLanding> moves;
  final ValueChanged<String> onMove;
  const LudoMoveChoices({super.key, required this.moves, required this.onMove});
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final choice in moves) ...[
          if (choice.number > 1) const SizedBox(width: 5),
          Expanded(
            child: Semantics(
              label: 'Move ${choice.number}, ${choice.label}',
              button: true,
              child: Material(
                color: choice.kind.color,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: ValueKey('landing-${choice.number}'),
                  onTap: () => onMove(choice.sources.first.pieceId),
                  child: SizedBox.expand(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(
                                radius: 11,
                                backgroundColor: const Color(0xff201137),
                                child: Text(
                                  '${choice.number}',
                                  style: TextStyle(
                                    color: choice.kind.color,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              LocalizedText(
                                choice.label,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xff201137),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
