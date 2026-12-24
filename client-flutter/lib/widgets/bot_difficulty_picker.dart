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
            for (final label in ['Easy', 'Medium', 'Hard', 'Extreme'])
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
          'extreme' => 'The bot plans ahead for all six possible next rolls.',
          _ => 'The bot favors captures and racing home.',
        }, style: theme.textTheme.bodySmall),
        const Divider(height: 24),
      ],
    );
  }
}

class MatchConnectionPicker extends StatefulWidget {
  const MatchConnectionPicker({
    super.key,
    required this.bots,
    required this.onOnline,
  });
  final Widget bots;
  final ValueChanged<bool> onOnline;

  @override
  State<MatchConnectionPicker> createState() => _MatchConnectionPickerState();
}

class _MatchConnectionPickerState extends State<MatchConnectionPicker> {
  bool online = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SegmentedButton<bool>(
        key: const Key('special-play-style'),
        segments: const [
          ButtonSegment(value: false, label: LocalizedText('Vs bots')),
          ButtonSegment(value: true, label: LocalizedText('Online')),
        ],
        selected: {online},
        onSelectionChanged: (s) {
          setState(() => online = s.single);
          widget.onOnline(online);
        },
      ),
      const SizedBox(height: 10),
      if (online)
        const LocalizedText(
          'Find players online. If the queue is empty you can practice with bots.',
        )
      else
        widget.bots,
      const SizedBox(height: 8),
    ],
  );
}
