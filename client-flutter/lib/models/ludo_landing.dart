import 'game_snapshot.dart';

enum LandingKind { move, safe, capture, finish }

// Preview only moves the game has authorized. Pieces on the same square can
// have the same destination. Keep their source IDs so each remains tappable.
class LudoLanding {
  final int number;
  final List<PieceState> sources;
  final List<PieceState> path;
  final LandingKind kind;
  final int captures;

  const LudoLanding(
    this.number,
    this.sources,
    this.path,
    this.kind,
    this.captures,
  );
  PieceState get target => path.last;
  String get label => switch (kind) {
    LandingKind.finish => 'Finish',
    LandingKind.capture => captures > 1 ? 'Capture ×$captures' : 'Capture',
    LandingKind.safe => sources.first.progress < 0 ? 'Start safe' : 'Safe',
    LandingKind.move => 'Move',
  };

  static const starts = [1, 14, 27, 40];
  static const safe = {1, 9, 14, 22, 27, 35, 40, 48};

  static List<LudoLanding> choices(GameSnapshot? game, int? me) {
    if (game == null ||
        me == null ||
        game.currentTurnSeat != me ||
        game.status != 'playing' ||
        game.mode == 'snakes_ladders' ||
        game.diceValue < 1 ||
        game.diceValue > 6 ||
        game.availableMoves.isEmpty)
      return const [];
    final owner = game.movingSeat(me);
    if (owner < 0 || owner >= starts.length) return const [];
    final groups = <int, List<PieceState>>{};
    for (final piece in game.pieces) {
      if (piece.seat != owner ||
          piece.state == 'finished' ||
          !game.availableMoves.contains(piece.pieceId))
        continue;
      final yard = piece.progress < 0;
      if (yard && game.diceValue != 6) continue;
      final end = yard ? 0 : piece.progress + game.diceValue;
      if (end <= 57) (groups[end] ??= []).add(piece);
    }
    final result = <LudoLanding>[];
    for (final group in groups.entries) {
      final first = group.value.first;
      final path = [
        for (var n = first.progress + 1; n <= group.key; n++)
          PieceState(
            pieceId: first.pieceId,
            seat: owner,
            progress: n,
            state: n == 57
                ? 'finished'
                : n >= 52
                ? 'home'
                : 'track',
            trackIndex: n >= 52 ? -1 : (starts[owner] + n) % 52,
          ),
      ];
      final target = path.last;
      final protected =
          target.progress >= 52 || safe.contains(target.trackIndex);
      final count = protected
          ? 0
          : game.pieces
                .where(
                  (p) =>
                      p.state == 'track' &&
                      !game.sameSide(owner, p.seat) &&
                      p.trackIndex == target.trackIndex,
                )
                .length;
      final kind = target.progress == 57
          ? LandingKind.finish
          : protected
          ? LandingKind.safe
          : count > 0
          ? LandingKind.capture
          : LandingKind.move;
      result.add(
        LudoLanding(result.length + 1, group.value, path, kind, count),
      );
    }
    return result;
  }
}
