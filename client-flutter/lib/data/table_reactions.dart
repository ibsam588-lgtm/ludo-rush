/// Use emoji as the wire format so older clients still display every cheer.
enum TableCheer {
  laugh('🤣', 'Laugh', '😆'),
  celebrate('🎊', 'Celebrate', '✨'),
  tease('😜', 'Tease', '🙃'),
  congratulate('🤗', 'Congrats', '👏'),
  knockout('💥', 'Knockout!', '⭐'),
  streak('🎲🔥', 'Six streak!', '🔥'),
  home('🏁', 'Token home!', '🏠');

  const TableCheer(this.emoji, this.label, this.spark);
  final String emoji;
  final String label;
  final String spark;

  static const alwaysAvailable = [laugh, celebrate, tease, congratulate];
  static TableCheer? parse(String emoji) =>
      values.where((cheer) => cheer.emoji == emoji).firstOrNull;
}

const tableEmojis = [
  '😀',
  '😂',
  '😍',
  '😎',
  '🥳',
  '🤩',
  '😅',
  '😮',
  '😭',
  '😤',
  '🤔',
  '😴',
  '🙌',
  '👏',
  '👍',
  '🤝',
  '💪',
  '✌️',
  '❤️',
  '🔥',
  '✨',
  '🎉',
  '🎲',
  '👑',
  '🏆',
  '🍀',
  '🚀',
  '💯',
  '🐍',
  '🪜',
  '🦊',
  '🐼',
];
const tablePhrases = [
  'Good luck!',
  'Nice move!',
  'Well played!',
  'Close one!',
  'Roll again!',
  'I need a six!',
  'Your turn!',
  'Good game!',
  'Let’s go!',
  'So close!',
  'What a roll!',
  'Comeback time!',
  'You got this!',
  'Thanks!',
  'Oops!',
  'Great capture!',
  'Safe at last!',
  'Race you home!',
  'Up we go!',
  'Snake surprise!',
  'One more game?',
  'That was fun!',
  'Lucky me!',
  'High five!',
];
