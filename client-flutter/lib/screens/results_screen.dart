import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/levelplay_ad_config.dart';
import '../state/app_state.dart';
import '../models/game_snapshot.dart';
import '../services/app_platform_service.dart';
import '../services/levelplay_ad_service.dart';
import '../services/sound_service.dart';
import '../theme/app_theme.dart';
import '../widgets/levelplay_banner.dart';
import '../widgets/cheer_crown.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/match_style.dart';
import '../widgets/season_sheet.dart';
import '../models/match_moment.dart';
import '../models/match_rewards.dart';
import '../l10n/localized_text.dart';

part 'match_recap.dart';

// ═══════════════════════════════════════════════════════════════════════════════
//  RESULTS SCREEN — Celebratory match end screen
// ═══════════════════════════════════════════════════════════════════════════════

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key});
  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen>
    with TickerProviderStateMixin {
  late final AnimationController _confettiCtrl;
  late final AnimationController _entryCtrl;
  late final AnimationController _glowCtrl;
  late final AnimationController _shimmerCtrl;

  late final Animation<double> _entryScale;
  late final Animation<double> _entryFade;
  bool _rewardInFlight = false;
  bool _rewardClaimed = false;
  bool _reduceMotion = false;
  bool _reviewCheckStarted = false;

  @override
  void initState() {
    super.initState();

    _confettiCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..forward();

    _entryCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _entryScale = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _entryCtrl, curve: Curves.elasticOut),
    );
    _entryFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
          parent: _entryCtrl,
          curve: const Interval(0, 0.4, curve: Curves.easeOut)),
    );

    _glowCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _shimmerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _entryCtrl.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_finishRoundAndMaybeRequestReview());
    });
  }

  Future<void> _finishRoundAndMaybeRequestReview() async {
    if (_reviewCheckStarted) return;
    _reviewCheckStarted = true;

    // Let the results transition settle before a possible win ad or review prompt.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    final state = context.read<AppState>();
    final snapshot = state.lastSnapshot;
    final won = snapshot?.status == 'finished' &&
        snapshot?.winnerPlayerId.isNotEmpty == true &&
        snapshot?.didWin(state.playerId) == true;
    await LevelPlayAdService.instance
        .showAfterCompletedRound(won: won, waitForDismissal: true);
    if (!mounted ||
        (Theme.of(context).platform != TargetPlatform.android &&
            Theme.of(context).platform != TargetPlatform.iOS)) {
      return;
    }

    final route = ModalRoute.of(context);
    final media = MediaQuery.of(context);
    if (snapshot == null ||
        snapshot.status != 'finished' ||
        snapshot.mode.trim().isEmpty ||
        snapshot.roomId.trim().isEmpty ||
        snapshot.updatedAt <= 0 ||
        snapshot.winnerPlayerId.trim().isEmpty ||
        !snapshot.didWin(state.playerId) ||
        !snapshot.seats
            .any((seat) => seat.playerId == snapshot.winnerPlayerId)) {
      return;
    }

    final focusedWidget = FocusManager.instance.primaryFocus?.context?.widget;
    final safeToPrompt = route?.isCurrent == true &&
        state.updateCheckComplete &&
        !state.forceUpdateRequired &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        media.viewInsets.bottom == 0 &&
        focusedWidget is! EditableText &&
        !LevelPlayAdService.instance.isFullScreenAdShowing;

    await state.recordCompletedMatchForReview(
      matchId: '${snapshot.roomId}:${snapshot.updatedAt}',
      safeToPrompt: safeToPrompt,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced) {
      for (final controller in [
        _confettiCtrl,
        _glowCtrl,
        _shimmerCtrl,
        _entryCtrl
      ]) {
        controller.stop();
        controller.value = 1;
      }
    } else if (_reduceMotion) {
      _glowCtrl.repeat(reverse: true);
      _shimmerCtrl.repeat(reverse: true);
    }
    _reduceMotion = reduced;
  }

  @override
  void dispose() {
    _confettiCtrl.dispose();
    _entryCtrl.dispose();
    _glowCtrl.dispose();
    _shimmerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final snapshot = state.lastSnapshot;
    final myId = state.playerId;
    final replayMode = snapshot?.mode ?? state.pendingMatchMode;
    final compact = MediaQuery.sizeOf(context).height < 700;

    bool won = false;
    String winnerName = 'Unknown';
    int? winnerSeat;
    final palette = MatchPalette.forTheme(
        replayMode == AppState.snakesLaddersMode
            ? state.snakesBoardTheme
            : state.ludoBoardTheme);
    if (snapshot != null) {
      won = snapshot.didWin(myId);
      for (final s in snapshot.seats) {
        if (s.playerId == snapshot.winnerPlayerId) {
          winnerName = snapshot.isTeam
              ? (s.seat.isEven ? 'Red + Yellow' : 'Blue + Green')
              : state.publicSeatName(s);
          winnerSeat = s.seat;
          break;
        }
      }
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      bottomNavigationBar: _ResultActions(
        state: state,
        won: won,
        winnerName: winnerName,
        mode: replayMode,
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Blurred dark backdrop
          MatchBackdrop(palette: palette),

          // Confetti (winner only)
          if (won && !_reduceMotion)
            AnimatedBuilder(
              animation: _confettiCtrl,
              builder: (_, __) => CustomPaint(
                painter: _ConfettiPainter(_confettiCtrl.value),
              ),
            ),

          // Floating glow orbs
          AnimatedBuilder(
            animation: _glowCtrl,
            builder: (_, __) => CustomPaint(
              painter: _ResultGlowPainter(_glowCtrl.value, won),
            ),
          ),

          // Modal card
          Center(
            child: FadeTransition(
              opacity: _entryFade,
              child: ScaleTransition(
                scale: _entryScale,
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                      horizontal: compact ? 12 : 20, vertical: 16),
                  child: Container(
                    decoration: BoxDecoration(
                      color: palette.background.withAlpha(245),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: won
                            ? const Color(0xAAFFD426)
                            : const Color(0x55FFFFFF),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: won
                              ? const Color(0x44FFD426)
                              : const Color(0x22FFFFFF),
                          blurRadius: 32,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    constraints: const BoxConstraints(maxWidth: 480),
                    padding: EdgeInsets.all(compact ? 12 : 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: CustomPaint(
                            painter: won && !_reduceMotion
                                ? _VictorySparks(_confettiCtrl)
                                : null,
                            child: Center(
                              child: snapshot?.isDraw == true
                                  ? const Icon(Icons.handshake_rounded,
                                      size: 56, color: goldColor)
                                  : snapshot?.isTeam == true
                                      ? const Icon(Icons.groups_rounded,
                                          size: 56, color: goldColor)
                                      : SizedBox(
                                          height: compact ? 76 : 110,
                                          child: FittedBox(
                                              child: _WinnerPortrait(
                                            preset: won
                                                ? state.avatarPreset
                                                : 12 + (winnerSeat ?? 0),
                                            imagePath: won
                                                ? state.avatarImagePath
                                                : null,
                                            name: won ? 'You' : winnerName,
                                          ))),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Result headline
                        _ResultHeadline(
                            won: won, winnerName: winnerName, state: state),
                        const SizedBox(height: 12),
                        if (!state.isSpectator) ...[
                          _RewardsRow(state: state),
                          if (state.lastMatchRewards != null)
                            _MatchRecap(
                                state: state,
                                progress: state.lastMatchRewards!.progress),
                        ],
                        if (won &&
                            LevelPlayAdService
                                .instance.supportsRewardedAds) ...[
                          const SizedBox(height: 10),
                          _RewardedBonusButton(
                            inFlight: _rewardInFlight,
                            claimed: _rewardClaimed,
                            onPressed: () => _claimLevelCompleteReward(state),
                          ),
                        ],
                        const SizedBox(height: 14),

                        // Player list
                        if (snapshot != null)
                          _PlayerList(
                              snapshot: snapshot, myId: myId, state: state),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _claimLevelCompleteReward(AppState state) async {
    if (_rewardInFlight || _rewardClaimed) return;
    setState(() => _rewardInFlight = true);
    final earned = await LevelPlayAdService.instance.showRewarded(
      placementName: 'LevelCompleteBonus',
    );
    if (!mounted) return;

    if (earned) {
      state.grantRewardedLevelComplete(
        points: LevelPlayAdConfig.levelCompleteRewardPoints,
        energyAmount: LevelPlayAdConfig.levelCompleteRewardEnergy,
      );
      _rewardClaimed = true;
    }
    setState(() => _rewardInFlight = false);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: LocalizedText(
            earned
                ? '+${LevelPlayAdConfig.levelCompleteRewardPoints} coins and +${LevelPlayAdConfig.levelCompleteRewardEnergy} energy added.'
                : 'Reward video is loading. Try again shortly.',
          ),
        ),
      );
  }
}

class _RewardedBonusButton extends StatelessWidget {
  final bool inFlight;
  final bool claimed;
  final VoidCallback onPressed;

  const _RewardedBonusButton({
    required this.inFlight,
    required this.claimed,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final label = claimed
        ? 'Bonus claimed'
        : inFlight
            ? 'Loading video...'
            : 'Watch video: +${LevelPlayAdConfig.levelCompleteRewardPoints} coins · +${LevelPlayAdConfig.levelCompleteRewardEnergy} energy';
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: claimed || inFlight ? null : onPressed,
        icon: Icon(claimed ? Icons.check_rounded : Icons.play_circle_fill),
        label: LocalizedText(label, textAlign: TextAlign.center),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF6A1B9A),
          foregroundColor: Colors.white,
          disabledBackgroundColor: Colors.white12,
          disabledForegroundColor: Colors.white54,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
    );
  }
}

// ── Trophy badge ─────────────────────────────────────────────────────────────

class _WinnerPortrait extends StatelessWidget {
  final int preset;
  final String? imagePath;
  final String name;
  const _WinnerPortrait(
      {required this.preset, required this.imagePath, required this.name});
  @override
  Widget build(BuildContext context) => Semantics(
      label: '$name, match winner',
      child: SizedBox(
          width: 128,
          height: 134,
          child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                Container(
                    width: 108,
                    height: 108,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                            colors: [Color(0xFFFFEBB5), Color(0xFFB07832)]),
                        boxShadow: [
                          BoxShadow(
                              color: goldColor.withAlpha(60),
                              blurRadius: 26,
                              spreadRadius: 2),
                          const BoxShadow(
                              color: Colors.black38,
                              blurRadius: 14,
                              offset: Offset(0, 8))
                        ]),
                    child: ProfileAvatarView(
                        preset: preset,
                        imagePath: imagePath,
                        celebration: 1,
                        mood: AvatarMood.winner)),
                const Positioned(
                    top: -7,
                    child: CustomPaint(
                        size: Size(46, 32), painter: CheerCrownPainter())),
              ])));
}

class _ResultHeadline extends StatelessWidget {
  final bool won;
  final String winnerName;
  final AppState state;
  const _ResultHeadline(
      {required this.won, required this.winnerName, required this.state});

  String get _summary {
    final game = state.lastSnapshot;
    final decision = _quickDecision(game);
    if (decision != null) return decision;
    if (game?.isDraw == true) {
      return 'Same number home and equal steps after five minutes.';
    }
    if (!won || game?.isTeam == true) return '$winnerName won the match';
    if (state.currentMatchIsBot && game?.mode != AppState.snakesLaddersMode) {
      return state.isCupMatch
          ? 'Season Cup · ${state.matchDifficultyLabel}'
          : 'Solo · ${state.matchDifficultyLabel} bot';
    }
    return 'You won the match!';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Banner
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: won
                  ? [const Color(0xFFFF6B35), const Color(0xFFE53935)]
                  : [const Color(0xFF455A64), const Color(0xFF263238)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          child: LocalizedText(
            state.lastSnapshot?.isDraw == true
                ? 'DRAW'
                : won
                    ? (state.lastSnapshot?.isTeam == true
                        ? 'TEAM VICTORY!'
                        : 'VICTORY!')
                    : state.isSpectator
                        ? 'MATCH OVER'
                        : 'BETTER LUCK NEXT TIME',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
              shadows: [Shadow(color: Colors.black38, blurRadius: 4)],
            ),
          ),
        ),
        const SizedBox(height: 10),
        LocalizedText(
          _summary,
          style: TextStyle(color: Colors.white.withAlpha(180), fontSize: 13),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

// ── Rewards row ──────────────────────────────────────────────────────────────

class _PlayerList extends StatelessWidget {
  final GameSnapshot snapshot;
  final String? myId;
  final AppState state;

  const _PlayerList({
    required this.snapshot,
    required this.myId,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final seats = [...snapshot.seats]..sort((a, b) {
        final aWon = snapshot.didWin(a.playerId);
        final bWon = snapshot.didWin(b.playerId);
        if (aWon != bWon) return aWon ? -1 : 1;
        return a.seat.compareTo(b.seat);
      });
    return Column(
      children: seats.asMap().entries.map((e) {
        final i = e.key;
        final s = e.value;
        final isWinner = snapshot.didWin(s.playerId);
        final isMe = s.playerId == myId;
        final color = AppColors.seatColor(s.seat);
        final publicName = isMe ? 'You' : state.publicSeatName(s);
        final score = snapshot.isQuick ? snapshot.quickScore(s.seat) : null;

        return Container(
          margin:
              EdgeInsets.only(bottom: i < snapshot.seats.length - 1 ? 6 : 0),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color:
                isWinner ? goldColor.withAlpha(20) : Colors.white.withAlpha(6),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isWinner ? goldColor.withAlpha(80) : Colors.white12,
              width: isWinner ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              // Seat dot
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: color.withAlpha(120), blurRadius: 4)
                  ],
                ),
              ),
              const SizedBox(width: 10),

              // Name
              Expanded(
                child: LocalizedText(
                  score == null
                      ? publicName
                      : '$publicName • ${score.home} home, ${score.steps} steps',
                  style: TextStyle(
                    color: isWinner ? Colors.white : Colors.white70,
                    fontSize: 13,
                    fontWeight: isWinner ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ),

              // Badge
              if (isWinner)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: goldColor.withAlpha(30),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: goldColor.withAlpha(100)),
                  ),
                  child: const LocalizedText('Winner',
                      style: TextStyle(
                        color: goldColor,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      )),
                )
              else
                const LocalizedText('-',
                    style: TextStyle(color: Colors.white24, fontSize: 13)),
            ],
          ),
        );
      }).toList(),
    );
  }
}

/// Firework trails flank the winner without obscuring the score or controls.
class _VictorySparks extends CustomPainter {
  final Animation<double> progress;
  _VictorySparks(this.progress) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width * .165, size.height * .42);
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var wave = 0; wave < 4; wave++) {
      final t = (progress.value - .09 - wave * .19) / .31;
      if (t <= 0 || t >= 1) continue;
      final center = Offset(
        size.width * (wave.isEven ? .18 : .82),
        size.height * (wave < 2 ? .36 : .53),
      );
      const colors = _ConfettiPainter.colors;
      final color = colors[(wave * 5) % colors.length];
      final opacity = 1 - t * t;
      paint
        ..style = PaintingStyle.stroke
        ..color = color.withValues(alpha: opacity * .48)
        ..strokeWidth = 2 * (1 - t);
      canvas.drawCircle(center, radius * t, paint);

      for (var i = 0; i < 18; i++) {
        final ray = Offset.fromDirection(
          (i + wave * .4) * math.pi / 9,
          radius * (i.isEven ? 1 : .72),
        );
        Offset point(double time) =>
            center +
            ray * (1 - math.pow(1 - time, 3).toDouble()) +
            Offset(0, radius * time * time * .64);
        final head = point(t);
        paint
          ..color = (i.isEven ? goldColor : color).withValues(alpha: opacity)
          ..strokeWidth = 1.3 + opacity;
        canvas.drawLine(point(math.max(0, t - .09)), head, paint);
        paint
          ..color = Colors.white.withValues(alpha: opacity)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(head, opacity * 1.6, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_VictorySparks old) => old.progress != progress;
}

class _ConfettiPainter extends CustomPainter {
  final double t;
  _ConfettiPainter(this.t);

  static const colors = [
    goldColor,
    boardRed,
    boardGreen,
    boardBlue,
    boardYellow,
    Color(0xFFE040FB),
    Color(0xFF00E5FF),
    Colors.white,
    Colors.pink,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (t >= 1) return;
    final p = Paint();
    for (int i = 0; i < 80; i++) {
      final baseX = ((i * 137 + 11) % 1000) / 1000.0 * size.width;
      final y = (t * 1.45 - (i % 10) * .035) * (size.height + 30) - 15;
      final x = baseX + math.sin(t * 5 + i * 0.4) * 22;

      p.color = colors[i % colors.length].withAlpha(
          ((180 + (i % 3) * 25) * ((1 - t) * 4).clamp(0, 1)).round());

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * 4 + i * 0.6);
      canvas.scale(1, .18 + .82 * math.cos(15 * t + i).abs());

      // Alternate shapes
      if (i % 3 == 0) {
        // Square
        canvas.drawRect(Rect.fromLTWH(-4, -4, 8, 5), p);
      } else if (i % 3 == 1) {
        // Circle
        canvas.drawCircle(Offset.zero, 4, p);
      } else {
        // Diamond
        final path = Path()
          ..moveTo(0, -5)
          ..lineTo(4, 0)
          ..lineTo(0, 5)
          ..lineTo(-4, 0)
          ..close();
        canvas.drawPath(path, p);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

// ── Result background glow ───────────────────────────────────────────────────

class _ResultGlowPainter extends CustomPainter {
  final double t;
  final bool won;
  _ResultGlowPainter(this.t, this.won);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..style = PaintingStyle.fill;
    final pulse = 0.5 + 0.5 * math.sin(t * math.pi * 2);

    // Top glow
    p.shader = ui.Gradient.radial(
      Offset(size.width * 0.5, 0),
      size.width * 0.6,
      [
        (won ? goldColor : Colors.white).withAlpha((pulse * 25).round()),
        Colors.transparent,
      ],
    );
    canvas.drawRect(Offset.zero & size, p);

    // Bottom glow
    p.shader = ui.Gradient.radial(
      Offset(size.width * 0.5, size.height),
      size.width * 0.5,
      [
        (won ? const Color(0xFFFF6B35) : Colors.blue)
            .withAlpha((pulse * 20).round()),
        Colors.transparent,
      ],
    );
    canvas.drawRect(Offset.zero & size, p);
    p.shader = null;
  }

  @override
  bool shouldRepaint(_ResultGlowPainter old) => old.t != t;
}
