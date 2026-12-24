import 'season_progress.dart';

/// The deltas actually applied for the completed match, before optional bonuses.
class MatchRewards {
  final int coins;
  final int rating;
  final bool practice;
  final MatchProgress progress;

  const MatchRewards({
    required this.coins,
    required this.rating,
    required this.practice,
    this.progress = const MatchProgress(),
  });
}

/// Captures can unlock goals before the last move. Freeze the starting counts
/// once and take the difference when the result is credited.
class SeasonCheckpoint {
  final String _day;
  final int _quarter, _stars, _captures;
  final Set<String> _earned;
  final Map<String, int> _counts;

  SeasonCheckpoint(SeasonProgress season, int onlineWins)
    : _day = season.day,
      _quarter = season.quarter,
      _stars = season.stars,
      _captures = season.lifetimeCaptures,
      _earned = {
        for (final badge in season.badges(onlineWins))
          if (badge.unlocked) badge.name,
      },
      _counts = {for (final m in season.missions) m.title: m.count};

  MatchProgress result(SeasonProgress season, int onlineWins) {
    return MatchProgress(
      stars: season.stars - (_quarter == season.quarter ? _stars : 0),
      captures: season.lifetimeCaptures - _captures,
      badges: List.unmodifiable([
        for (final badge in season.badges(onlineWins))
          if (badge.unlocked && !_earned.contains(badge.name)) badge.name,
      ]),
      advanced: List.unmodifiable([
        for (final m in season.missions)
          if (m.count > (_day == season.day ? _counts[m.title] ?? 0 : 0)) m,
      ]),
    );
  }
}

/// Immutable so viewing a result after midnight or claiming a separate
/// bonus can't rewrite the match receipt.
class MatchProgress {
  final int stars, captures;
  final List<String> badges;
  final List<Mission> advanced;

  const MatchProgress({
    this.stars = 0,
    this.captures = 0,
    this.badges = const [],
    this.advanced = const [],
  });
}
