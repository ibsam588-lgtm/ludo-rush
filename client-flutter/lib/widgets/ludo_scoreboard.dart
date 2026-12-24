import 'package:flutter/material.dart';
import '../models/game_snapshot.dart';
import '../theme/app_theme.dart';
import '../l10n/localized_text.dart';
import 'match_style.dart';

class LudoScoreboard extends StatelessWidget {
  final GameSnapshot game;
  final int? mySeat;
  final String turn;
  final Widget? clock, turnTimer;
  final String Function(SeatState) name;
  const LudoScoreboard({
    super.key,
    required this.game,
    required this.mySeat,
    required this.name,
    required this.turn,
    this.clock,
    this.turnTimer,
  });

  @override
  Widget build(BuildContext context) {
    final left =
        game.seats.where((s) => s.seat == mySeat).firstOrNull ??
        game.seats.first;
    final right = game.seats.firstWhere(
      (s) => !game.sameSide(left.seat, s.seat),
    );
    final us = game.quickScore(left.seat);
    final them = game.quickScore(right.seat);
    final lead = game.isQuick ? game.quickClockWinner() : '';
    final palette = MatchStyle.of(context);
    final local = mySeat != null;
    final leader = lead.isEmpty
        ? 'Tied'
        : lead == left.playerId
        ? local
              ? 'You lead'
              : '${name(left)} leads'
        : '${name(right)} leads';
    final ownTurn = game.currentTurnSeat == mySeat;
    Widget side(SeatState seat, ({int home, int steps}) score) {
      final colors = [
        AppColors.seatColor(seat.seat),
        if (game.isTeam) AppColors.seatColor((seat.seat + 2) % 4),
      ];
      final home = game.isTeam
          ? game.pieces
                .where(
                  (p) =>
                      game.sameSide(seat.seat, p.seat) && p.state == 'finished',
                )
                .length
          : score.home;
      final label = game.isTeam
          ? seat.seat.isEven
                ? 'Red + Yellow'
                : 'Blue + Green'
          : seat.seat == mySeat
          ? 'You'
          : name(seat);
      final first = game.isQuick && lead == seat.playerId;
      return Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final color in colors)
                      Container(
                        width: 10,
                        height: 10,
                        margin: const EdgeInsets.only(right: 3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color,
                          border: Border.all(color: Colors.white70),
                        ),
                      ),
                    LocalizedText(
                      label.characters.length > 10 && !game.isTeam
                          ? '${label.characters.take(9)}…'
                          : label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$home/${game.isTeam ? 8 : 2} home',
                style: TextStyle(
                  height: 1.1,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: first ? goldColor : Colors.white,
                ),
              ),
              if (game.isQuick)
                Text(
                  '${score.steps} steps',
                  style: const TextStyle(
                    height: 1.1,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white70,
                  ),
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 8; i++)
                      Container(
                        width: 7,
                        height: 5,
                        margin: const EdgeInsets.symmetric(
                          horizontal: 1,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: i < home ? goldColor : Colors.white24,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 9),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: palette.panel),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: ownTurn ? palette.accent : Colors.white30,
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                side(left, us),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (clock != null)
                          clock!
                        else
                          const LocalizedText(
                            '2 vs 2',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: goldColor,
                            ),
                          ),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (game.isTeam && local)
                                const Icon(
                                  Icons.arrow_back_rounded,
                                  size: 16,
                                  color: Colors.white,
                                ),
                              LocalizedText(
                                game.isQuick
                                    ? leader
                                    : local
                                    ? 'Your team'
                                    : 'Teams',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                side(right, them),
              ],
            ),
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 9,
                height: 9,
                margin: const EdgeInsets.only(right: 5),
                decoration: BoxDecoration(
                  color: AppColors.seatColor(game.currentTurnSeat),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white70),
                ),
              ),
              Flexible(
                child: Semantics(
                  liveRegion: true,
                  child: LocalizedText(
                    turn,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: ownTurn ? palette.accent : Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
              if (turnTimer != null) ...[const SizedBox(width: 8), turnTimer!],
            ],
          ),
        ],
      ),
    );
  }
}
