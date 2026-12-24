import 'package:flutter/material.dart';

import '../l10n/localized_text.dart';

class BotDifficultyPicker extends StatefulWidget {
  const BotDifficultyPicker({
    super.key,
    required this.initialDifficulty,
    required this.onChanged,
  });

  final String initialDifficulty;
  final ValueChanged<String> onChanged;

  @override
  State<BotDifficultyPicker> createState() => _BotDifficultyPickerState();
}

class _BotDifficultyPickerState extends State<BotDifficultyPicker> {
  late String selected = widget.initialDifficulty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LocalizedText('Bot difficulty', style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          showSelectedIcon: false,
          expandedInsets: EdgeInsets.zero,
          style: SegmentedButton.styleFrom(
            selectedBackgroundColor: theme.colorScheme.primary,
            selectedForegroundColor: theme.colorScheme.onPrimary,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            minimumSize: const Size(0, 44),
          ),
          segments: [
            for (final label in ['Easy', 'Medium', 'Hard'])
              ButtonSegment(
                value: label.toLowerCase(),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: LocalizedText(label),
                ),
              ),
          ],
          selected: {selected},
          onSelectionChanged: (values) {
            setState(() => selected = values.single);
            widget.onChanged(selected);
          },
        ),
        const SizedBox(height: 6),
        LocalizedText(switch (selected) {
          'easy' => 'The bot picks a legal move at random.',
          'hard' => 'The bot looks for captures and moves out of danger.',
          _ => 'The bot favors captures and racing home.',
        }, style: theme.textTheme.bodySmall),
        const Divider(height: 24),
      ],
    );
  }
}
