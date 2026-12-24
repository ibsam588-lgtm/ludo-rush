import 'dart:convert';

class PieceState {
  final String pieceId;
  final int seat;
  final String state; // "yard", "track", "home", "finished"
  final int progress; // -1=yard, 0-51=track, 52-56=home lane, >=57=finished
  final int trackIndex; // explicit PATH index (-1 if not set)

  const PieceState({
    required this.pieceId,
    required this.seat,
    required this.state,
    required this.progress,
    required this.trackIndex,
  });

  factory PieceState.fromJson(Map<String, dynamic> j) {
    return PieceState(
      pieceId: j['pieceId'] as String? ?? '',
      seat: j['seat'] as int? ?? 0,
      state: j['state'] as String? ?? 'yard',
      progress: j['progress'] as int? ?? -1,
      trackIndex: j['trackIndex'] as int? ?? -1,
    );
  }
}

class SeatState {
  final int seat;
  final String playerId;
  final String displayName;
  final bool isBot;
  final bool connected;
  final bool resigned;
  final int missedTurns;

  const SeatState({
    required this.seat,
    required this.playerId,
    required this.displayName,
    required this.isBot,
    this.connected = true,
    this.resigned = false,
    this.missedTurns = 0,
  });

  factory SeatState.fromJson(Map<String, dynamic> j) {
    return SeatState(
      seat: j['seat'] as int? ?? 0,
      playerId: j['playerId'] as String? ?? '',
      displayName: j['displayName'] as String? ?? 'Player',
      isBot: j['isBot'] as bool? ?? false,
      connected: j['connected'] as bool? ?? true,
      resigned: j['resigned'] as bool? ?? false,
      missedTurns: j['missedTurns'] as int? ?? 0,
    );
  }
}

class GameSnapshot {
  static const quickMode = 'quick_2p';
  static const teamMode = 'team_4p';
  static const quickDuration = Duration(minutes: 5);
  static const quickTurnDuration = Duration(seconds: 15);

  final String roomId;
  final List<SeatState> seats;
  final List<PieceState> pieces;
  final int diceValue;
  final int currentTurnSeat;
  final String status; // "waiting", "playing", "finished"
  final List<String> availableMoves;
  final String winnerPlayerId;
  final String mode;
  final int turnStartedAt;
  final int turnDeadlineAt;
  final int matchDeadlineAt;
  final int updatedAt;

  const GameSnapshot({
    this.roomId = '',
    required this.seats,
    required this.pieces,
    required this.diceValue,
    required this.currentTurnSeat,
    required this.status,
    required this.availableMoves,
    required this.winnerPlayerId,
    required this.mode,
    this.turnStartedAt = 0,
    this.turnDeadlineAt = 0,
    this.matchDeadlineAt = 0,
    this.updatedAt = 0,
  });

  factory GameSnapshot.fromJson(Map<String, dynamic> j) {
    final seatsRaw = j['seats'] as List<dynamic>? ?? [];
    final piecesRaw = j['pieces'] as List<dynamic>? ?? [];
    final movesRaw = j['availableMoves'] as List<dynamic>? ?? [];

    return GameSnapshot(
      roomId: j['roomId'] as String? ?? '',
      seats: seatsRaw
          .map((s) => SeatState.fromJson(s as Map<String, dynamic>))
          .toList(),
      pieces: piecesRaw
          .map((p) => PieceState.fromJson(p as Map<String, dynamic>))
          .toList(),
      diceValue: j['diceValue'] as int? ?? 0,
      currentTurnSeat: j['currentTurnSeat'] as int? ?? -1,
      status: j['status'] as String? ?? 'waiting',
      availableMoves: movesRaw.map((m) => m.toString()).toList(),
      winnerPlayerId: j['winnerPlayerId'] as String? ?? '',
      mode: j['mode'] as String? ?? 'classic_2p',
      turnStartedAt: j['turnStartedAt'] as int? ?? 0,
      turnDeadlineAt: j['turnDeadlineAt'] as int? ?? 0,
      matchDeadlineAt: j['matchDeadlineAt'] as int? ?? 0,
      updatedAt: j['updatedAt'] as int? ?? 0,
    );
  }

  bool get isQuick => mode == quickMode;
  bool get isTeam => mode == teamMode;
  bool get isDraw => isQuick && status == 'finished' && winnerPlayerId.isEmpty;

  bool sameSide(int a, int b) => a == b || (isTeam && a % 2 == b % 2);

  // After bringing their four tokens home, a player can help the partner.
  int movingSeat(int seat) {
    if (!isTeam) return seat;
    final own = pieces.where((p) => p.seat == seat);
    return own.isNotEmpty && own.every((p) => p.state == 'finished')
        ? (seat + 2) % 4
        : seat;
  }

  // A real player whose seat was surrendered or handed to a bot no longer
  // receives the bot's rewards, even when the bot wins for the team.
  bool forfeitedBy(String? playerId) => seats.any(
    (s) =>
        s.playerId == playerId &&
        (s.resigned ||
            (s.isBot &&
                !s.playerId.startsWith('bot_') &&
                !s.playerId.startsWith('local_bot_'))),
  );

  bool didWin(String? playerId) {
    if (playerId == null || winnerPlayerId.isEmpty || forfeitedBy(playerId))
      return false;
    if (winnerPlayerId == playerId) return true;
    if (!isTeam) return false;
    final winner = seats.where((s) => s.playerId == winnerPlayerId).firstOrNull;
    return winner != null &&
        seats.any(
          (s) => s.playerId == playerId && sameSide(s.seat, winner.seat),
        );
  }

  // Leaving the yard counts as one step. Finished tokens take priority
  // over steps. Equal scores are a genuine draw.
  ({int home, int steps}) quickScore(int seat) {
    var home = 0;
    var steps = 0;
    for (final piece in pieces.where((p) => p.seat == seat)) {
      if (piece.state == 'finished') home++;
      steps += piece.progress + 1;
    }
    return (home: home, steps: steps);
  }

  String quickClockWinner() {
    final a = quickScore(seats.first.seat);
    final b = quickScore(seats.last.seat);
    final delta = a.home != b.home ? a.home - b.home : a.steps - b.steps;
    if (delta == 0) return '';
    return (delta > 0 ? seats.first : seats.last).playerId;
  }

  static GameSnapshot? tryParse(String text) {
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      return GameSnapshot.fromJson(j);
    } catch (_) {
      return null;
    }
  }
}
