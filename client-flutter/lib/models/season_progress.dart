import 'dart:convert';
import 'dart:math';

import 'game_snapshot.dart';

enum RankedLeague {
  bronze('Bronze', 0),
  silver('Silver', 1100),
  gold('Gold', 1250),
  diamond('Diamond', 1500),
  champion('Champion', 1800);

  const RankedLeague(this.title, this.minimum);
  final String title;
  final int minimum;

  static RankedLeague forRating(int rating) =>
      values.lastWhere((l) => rating >= l.minimum, orElse: () => bronze);
  RankedLeague? get next =>
      index + 1 < values.length ? values[index + 1] : null;
}

typedef Mission = ({String title, int count, int goal});
typedef BadgeMilestone = ({String name, String need, bool unlocked});

/// Personal, device-local achievements. None of these counters mint coins,
/// affect the dice, or change the server's competitive rating.
class SeasonProgress {
  SeasonProgress._(this.day, this.quarter);

  final String day;
  final int quarter;
  int captures = 0, wins = 0, fullBoards = 0, stars = 0;
  int lifetimeCaptures = 0, lifetimeWins = 0, cups = 0;
  int attempts = 1, round = 0;
  bool eliminated = false,
      quickWin = false,
      teamWin = false,
      extremeWin = false;
  String lastResultId = '';

  static String utcDay(DateTime at) =>
      at.toUtc().toIso8601String().substring(0, 10);
  String get season => '${quarter ~/ 4} · Season ${quarter % 4 + 1}';
  String get endDate =>
      utcDay(DateTime.utc(quarter ~/ 4, (quarter % 4 + 1) * 3 + 1, 0));

  static SeasonProgress load(String raw, DateTime at) {
    final utc = at.toUtc();
    final progress = SeasonProgress._(
      utcDay(utc),
      utc.year * 4 + (utc.month - 1) ~/ 3,
    );
    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return progress;
      data = decoded;
    } on FormatException {
      return progress;
    }
    int count(String key) {
      final value = data[key];
      return value is int && value >= 0 ? value : 0;
    }

    progress
      ..lifetimeCaptures = count('totalCaptures')
      ..lifetimeWins = count('totalWins')
      ..cups = count('cups')
      ..quickWin = data['quick'] == true
      ..teamWin = data['team'] == true
      ..extremeWin = data['extreme'] == true
      ..lastResultId = data['last'] is String ? data['last'] as String : '';
    if (data['quarter'] == progress.quarter) {
      progress
        ..stars = count('stars')
        ..attempts = max(1, count('attempts'))
        ..round = count('round').clamp(0, 3)
        ..eliminated = data['out'] == true;
    }
    if (data['day'] == progress.day) {
      progress
        ..captures = count('captures')
        ..wins = count('wins')
        ..fullBoards = count('full');
    }
    return progress;
  }

  String encode() => jsonEncode({
    'day': day,
    'quarter': quarter,
    'stars': stars,
    'attempts': attempts,
    'round': round,
    'out': eliminated,
    'captures': captures,
    'wins': wins,
    'full': fullBoards,
    'totalCaptures': lifetimeCaptures,
    'totalWins': lifetimeWins,
    'cups': cups,
    'quick': quickWin,
    'team': teamWin,
    'extreme': extremeWin,
    'last': lastResultId,
  });

  List<Mission> get missions => [
    (title: 'Capture 3 opposing tokens', count: min(3, captures), goal: 3),
    (title: 'Win 2 matches', count: min(2, wins), goal: 2),
    (
      title: 'Bring all 4 tokens home in one match',
      count: min(1, fullBoards),
      goal: 1,
    ),
  ];
  int get completed => missions.where((m) => m.count == m.goal).length;

  List<BadgeMilestone> badges(int onlineWins) => [
    (
      name: 'First win',
      need: 'Win a match',
      unlocked: lifetimeWins > 0 || onlineWins > 0,
    ),
    (
      name: 'Hunter',
      need: 'Capture 10 tokens',
      unlocked: lifetimeCaptures >= 10,
    ),
    (name: 'Sprinter', need: 'Win Quick Ludo', unlocked: quickWin),
    (name: 'Team player', need: 'Share a team victory', unlocked: teamWin),
    (name: 'Giant slayer', need: 'Beat an Extreme bot', unlocked: extremeWin),
    (name: 'All-star', need: 'Earn 7 stars this season', unlocked: stars >= 7),
    (name: 'Cup winner', need: 'Win a season cup', unlocked: cups > 0),
  ];

  bool recordCapture(GameSnapshot before, GameSnapshot after, int seat) {
    if (before.roomId != after.roomId ||
        before.status != 'playing' ||
        before.currentTurnSeat != seat ||
        before.mode != after.mode)
      return false;
    final yards = after.pieces
        .where((p) => p.state == 'yard')
        .map((p) => p.pieceId)
        .toSet();
    final count = before.pieces
        .where(
          (p) =>
              !before.sameSide(p.seat, seat) &&
              p.state == 'track' &&
              yards.contains(p.pieceId),
        )
        .length;
    if (count == 0) return false;
    final old = completed;
    captures += count;
    lifetimeCaptures += count;
    stars += completed - old;
    return true;
  }

  bool finish(
    GameSnapshot game,
    String? playerId, {
    bool cup = false,
    bool extreme = false,
  }) {
    if (game.status != 'finished' ||
        playerId == null ||
        (game.roomId.isNotEmpty && lastResultId == game.roomId))
      return false;
    final seat = game.seats.where((s) => s.playerId == playerId).firstOrNull;
    if (seat == null) return false;
    lastResultId = game.roomId;
    final old = completed;
    if (game.pieces
            .where((p) => p.seat == seat.seat && p.state == 'finished')
            .length >=
        4) {
      fullBoards++;
    }
    final won = game.didWin(playerId);
    if (won) {
      wins++;
      lifetimeWins++;
      if (game.isQuick) quickWin = true;
      if (game.isTeam) teamWin = true;
      if (extreme) extremeWin = true;
    }
    stars += completed - old;
    if (cup && !cupOver && !game.isDraw) {
      if (won) {
        round++;
        if (round == 3) cups++;
      } else {
        eliminated = true;
      }
    }
    return true;
  }

  bool get cupOver => round == 3 || eliminated;
  String get cupLevel => const ['medium', 'hard', 'extreme'][min(round, 2)];
  static const rounds = ['Quarterfinal', 'Semifinal', 'Final'];
  void restartCup() {
    if (!cupOver) return;
    attempts++;
    round = 0;
    eliminated = false;
  }

  // Index 0 is always the human's side. Every other pairing is simulated
  // once per cup seed, so reopening a bracket never rerolls its opponents.
  List<List<String>> bracket(String player) {
    final draw = Random(quarter * 100003 + attempts);
    final bots = [
      'Bot Nova',
      'Bot Jade',
      'Bot Leo',
      'Bot Mika',
      'Bot Pip',
      'Bot Zoya',
      'Bot Ash',
    ]..shuffle(draw);
    final stages = [
      [player, ...bots],
    ];
    for (int r = 0; r < 3; r++) {
      final entries = stages.last;
      final next = <String>[];
      for (int i = 0; i < entries.length; i += 2) {
        final randomSide = draw.nextInt(2);
        final advanced = r < round || cupOver;
        if (!advanced || entries[i].isEmpty || entries[i + 1].isEmpty) {
          next.add('');
        } else if (i == 0 && r < round) {
          next.add(player);
        } else if (i == 0 && eliminated && r == round) {
          next.add(entries[1]);
        } else {
          next.add(entries[i + randomSide]);
        }
      }
      stages.add(next);
    }
    return stages;
  }

  String get opponent => cupOver ? '' : bracket('You')[round][1];
}
