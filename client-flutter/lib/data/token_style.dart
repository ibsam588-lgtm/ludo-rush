/// Cosmetic only. The selected shape never changes a piece's color or hit area.
enum TokenStyle {
  classic('Classic'),
  crown('Crown'),
  comet('Comet'),
  gem('Gem');

  const TokenStyle(this.label);
  final String label;

  static TokenStyle fromPreference(String value) =>
      values.where((style) => style.name == value).firstOrNull ?? classic;
}
