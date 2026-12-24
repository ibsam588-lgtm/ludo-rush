import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';
import '../widgets/play_lesson.dart';
import '../models/game_snapshot.dart';
import '../models/ludo_landing.dart';
import '../widgets/ludo_move_choices.dart';
import '../widgets/ludo_scoreboard.dart';
import '../services/sound_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ludo_board.dart';
import '../widgets/snakes_ladders_board.dart';
import '../widgets/dice_widget.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/six_celebration.dart';
import '../widgets/board_cheer.dart';
import '../data/table_reactions.dart';
import '../widgets/match_style.dart';
import '../widgets/private_room_invite.dart';
import '../models/match_moment.dart';
import '../l10n/localized_text.dart';
import '../l10n/ludo_strings.dart';

String _shortNumber(int value) {
  if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
  if (value >= 10000) return '${(value / 1000).toStringAsFixed(1)}K';
  return value.toString();
}

// -----------------------------------------------------------------------------
// GAME SCREEN - Live match view with fixed board sizing
// -----------------------------------------------------------------------------

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with TickerProviderStateMixin {
  final _diceKey = GlobalKey<DiceWidgetState>();
  int _prevRollSequence = 0;
  bool _rolling = false;
  bool _piecesMoving = false;
  final _boardScroll = ScrollController();
  String? _positionedBoardMode;
  GameSnapshot? _seenSnapshot;
  MatchMoment? _moment;
  int _avatarSequence = 0;
  Timer? _momentTimer;
  Timer? _cheerTimer;
  TableCheer? _signature;
  String? _previousSixBy;
  String? _reactionSender;
  int _bubbleSequence = 0;

  void _offerCheer(TableCheer cheer) {
    _cheerTimer?.cancel();
    setState(() => _signature = cheer);
    _cheerTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _signature = null);
    });
  }

  void _sendEmoji(String emoji) {
    final state = context.read<AppState>();
    if (state.isSpectator) return;
    SoundService.tap();
    if (_signature?.emoji == emoji) {
      _cheerTimer?.cancel();
      _signature = null;
    }
    state.sendReaction(emoji);
    _showQuickBubble(emoji, isEmoji: true, sender: state.playerId);
  }

  void _showMoment(MatchMoment moment) {
    _momentTimer?.cancel();
    if (moment.mood == AvatarMood.capture) _offerCheer(TableCheer.knockout);
    if (moment.mood == AvatarMood.home) _offerCheer(TableCheer.home);
    setState(() {
      _moment = moment;
      _avatarSequence++;
    });
    _momentTimer = Timer(const Duration(milliseconds: 1700), () {
      if (mounted) setState(() => _moment = null);
    });
  }

  void _onMotionChanged(bool moving) {
    if (mounted && _piecesMoving != moving)
      setState(() => _piecesMoving = moving);
  }

  int _sixSequence = 0;
  bool _quitDialogOpen = false;
  bool _quitting = false;
  Timer? _quickBubbleTimer;
  String? _quickBubbleText;
  bool _quickBubbleIsEmoji = false;
  int _prevReactionSequence = 0;
  Timer? _clockTimer;
  int? _followedSnakeProgress;
  DateTime? _manualSnakeScrollUntil;
  int _lastWarnedDeadline = 0;
  bool _tutorialScheduled = false;

  late final AnimationController _bgCtrl;
  late final AnimationController _turnPulse;

  @override
  void initState() {
    super.initState();
    _bgCtrl =
        AnimationController(vsync: this, duration: const Duration(seconds: 10))
          ..repeat(reverse: true);
    _turnPulse = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    _clockTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted) return;
      final state = context.read<AppState>();
      state.expireLocalTurnIfNeeded();
      final snap = state.lastSnapshot;
      if (snap?.status != 'playing') return;
      final left = snap!.turnDeadlineAt - DateTime.now().millisecondsSinceEpoch;
      if (left > 0 &&
          left <= 5000 &&
          _lastWarnedDeadline != snap.turnDeadlineAt) {
        _lastWarnedDeadline = snap.turnDeadlineAt;
        if (snap.currentTurnSeat == state.mySeat) {
          SoundService.warning();
        }
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _quickBubbleTimer?.cancel();
    _momentTimer?.cancel();
    _cheerTimer?.cancel();
    _boardScroll.dispose();
    _clockTimer?.cancel();
    _bgCtrl.dispose();
    _turnPulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, state, _) {
        final snapshot = state.lastSnapshot;
        final palette = MatchPalette.forTheme(
            snapshot?.mode == AppState.snakesLaddersMode
                ? state.snakesBoardTheme
                : state.ludoBoardTheme);
        final reduced = MediaQuery.disableAnimationsOf(context);
        if (!identical(snapshot, _seenSnapshot)) {
          final moment = snapshot == null
              ? null
              : MatchMoment.between(_seenSnapshot, snapshot);
          _seenSnapshot = snapshot;
          if (moment != null)
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _showMoment(moment);
            });
        }

        final pendingRoll = state.lastRollSequence != _prevRollSequence &&
            state.lastRollValue > 0;
        if (snapshot != null) {
          final rollSequence = state.lastRollSequence;
          final rollValue = state.lastRollValue;
          final rollerId = state.lastRollPlayerId;
          if (pendingRoll) {
            final streak = rollValue == 6 &&
                rollerId != null &&
                rollerId == _previousSixBy &&
                rollSequence == _prevRollSequence + 1;
            _previousSixBy = rollValue == 6 ? rollerId : null;
            _prevRollSequence = rollSequence;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              final dice = _diceKey.currentState;
              if (dice == null) return;
              setState(() => _rolling = true);
              dice.startRoll(rollValue, () {
                if (!mounted) return;
                setState(() {
                  _rolling = false;
                  if (rollValue == 6) _sixSequence++;
                });
                if (rollValue == 6) {
                  if (streak) _offerCheer(TableCheer.streak);
                  final roller =
                      snapshot.seats.where((s) => s.playerId == rollerId);
                  if (roller.isNotEmpty)
                    _showMoment(MatchMoment(
                        roller.first.seat, AvatarMood.lucky, 'Lucky six!'));
                }
              });
            });
          }
          final reactionSequence = state.reactionSequence;
          if (reactionSequence != _prevReactionSequence &&
              state.lastReactionText != null &&
              state.lastReactionPlayerId != state.playerId) {
            _prevReactionSequence = reactionSequence;
            final text = state.lastReactionText!;
            final sender = state.lastReactionPlayerId;
            final isEmoji = state.lastReactionIsEmoji;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                _showQuickBubble(text, isEmoji: isEmoji, sender: sender);
              }
            });
          }
        }

        final mySeat = state.mySeat;
        final myTurn = snapshot?.currentTurnSeat == mySeat;
        final canRoll = snapshot?.status == 'playing' &&
            myTurn &&
            (snapshot?.diceValue ?? 0) == 0 &&
            !_rolling &&
            !_piecesMoving;
        final legalCount = snapshot?.availableMoves.length ?? 0;
        final seatColor =
            mySeat != null ? AppColors.seatColor(mySeat) : goldColor;
        final snakesTable = snapshot?.mode == AppState.snakesLaddersMode;
        if (snapshot?.status == 'playing' &&
            state.privateInviteCode == null && !state.isSpectator &&
            !(snakesTable ? state.snakesTutorialSeen : state.gameTutorialSeen) &&
            !_tutorialScheduled) {
          _tutorialScheduled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _showFirstMatchGuide(context, state, snakesTable);
          });
        }
        if (snakesTable && snapshot != null && mySeat != null) {
          final progress = snapshot.pieces
              .where((piece) => piece.seat == mySeat)
              .map((piece) => piece.progress)
              .firstOrNull;
          if (progress != null && progress != _followedSnakeProgress) {
            _followedSnakeProgress = progress;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _followMySnakesToken(progress, animated: true);
            });
          }
        }
        if (snapshot != null && _positionedBoardMode != snapshot.mode) {
          _positionedBoardMode = snapshot.mode;
          if (snakesTable) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _boardScroll.hasClients) {
                // The starting squares are at the bottom of a Snakes board.
                _boardScroll.jumpTo(_boardScroll.position.maxScrollExtent);
              }
            });
          }
        }

        return MatchStyle(
            palette: palette,
            child: PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) _showQuitDialog(context, state);
              },
              child: Scaffold(
                backgroundColor: const Color(0xFF1A0520),
                body: Stack(
                  children: [
                    Positioned.fill(
                        child: RepaintBoundary(
                      child: snakesTable || reduced
                          ? MatchBackdrop(palette: palette)
                          : AnimatedBuilder(
                              animation: _bgCtrl,
                              builder: (_, __) => MatchBackdrop(
                                  palette: palette, phase: _bgCtrl.value),
                            ),
                    )),
                    SafeArea(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final compact = constraints.maxHeight < 760;
                          final tight = compact && !snakesTable && snapshot?.status == 'playing';
                          final topBarHeight = tight ? 44.0 : compact ? 50.0 : 58.0;
                          final heroHeight = compact ? 90.0 : 104.0;
                          final actionHeight = snakesTable
                              ? (compact ? 158.0 : 188.0)
                              : (tight ? 143.0 : compact ? 166.0 : 188.0);
                          final boardGap = compact ? 5.0 : 8.0;
                          final boardAspect = snakesTable ? 1.13 : 1.0;
                          final availableWidth =
                              math.min(560.0, constraints.maxWidth - 14);
                          // Leave room for the header gap, dock margin and footer.
                          final boardSpace = constraints.maxHeight -
                              topBarHeight - heroHeight - actionHeight -
                              boardGap - (compact ? 4 : 6) - 12;
                          final boardWidth = snakesTable
                              ? availableWidth
                              : math.min(availableWidth, math.max(160.0, boardSpace - 4));
                          final boardHeight = boardWidth * boardAspect;
                          final surface = snakesTable
                              ? SnakesLaddersBoard(
                                  snapshot: snapshot,
                                  mySeat: mySeat,
                                  tokenStyle: state.tokenStyle,
                                  onMotionChanged: _onMotionChanged,
                                  onUserTouch: _pauseSnakeAutoFollow,
                                  boardTheme: state.snakesBoardTheme,
                                  onPieceTap: state.movePiece,
                                )
                              : LudoBoard(
                                  snapshot: snapshot,
                                  mySeat: mySeat,
                                  tokenStyle: state.tokenStyle,
                                  onMotionChanged: _onMotionChanged,
                                  boardTheme: state.ludoBoardTheme,
                                  onPieceTap: state.movePiece,
                                  showWaitingOverlay: false,
                                  showMoves: !_rolling && !pendingRoll && !state.isSpectator,
                                );

                          final sender = snapshot?.seats
                              .where((seat) => seat.playerId == _reactionSender)
                              .firstOrNull;
                          final board = Stack(fit: StackFit.expand, children: [
                            surface,
                            if (_quickBubbleIsEmoji && _quickBubbleText != null)
                              BoardCheer(
                                key: ValueKey(_bubbleSequence),
                                emoji: _quickBubbleText!,
                                sender: sender == null
                                    ? state.displayName
                                    : state.publicSeatName(sender),
                                color: sender == null
                                    ? seatColor
                                    : AppColors.seatColor(sender.seat),
                              ),
                          ]);

                          // On a wide window the portrait stack leaves almost
                          // no room for the board. Put the board beside the
                          // players and controls instead of forcing scrolling
                          // through a tiny strip on tablets and foldables.
                          if (constraints.maxWidth >
                              constraints.maxHeight * 1.35) {
                            final landscapeBoardWidth = math.max(
                                1.0,
                                math.min(
                                    (constraints.maxHeight -
                                            topBarHeight -
                                            18) /
                                        boardAspect,
                                    constraints.maxWidth / 2 - 16));
                            final landscapeActionHeight = math.max(
                                100.0,
                                math.min(
                                    158.0,
                                    constraints.maxHeight -
                                        topBarHeight -
                                        heroHeight -
                                        14));
                            return Column(children: [
                              SizedBox(
                                height: topBarHeight,
                                child: _GameTopBar(
                                  state: state,
                                  snapshot: snapshot,
                                  mySeat: mySeat,
                                  onMenu: () => _showQuitDialog(context, state),
                                  onVoice: () => _showVoiceSheet(context),
                                ),
                              ),
                              Expanded(
                                  child: Row(children: [
                                Expanded(
                                    child: Stack(children: [
                                  Positioned.fill(
                                      child: Scrollbar(
                                    controller: _boardScroll,
                                    thumbVisibility: true,
                                    interactive: true,
                                    child: SingleChildScrollView(
                                      key: const ValueKey('match-board-scroll'),
                                      controller: _boardScroll,
                                      physics: const ClampingScrollPhysics(),
                                      dragStartBehavior: snakesTable
                                          ? DragStartBehavior.down
                                          : DragStartBehavior.start,
                                      child: Center(
                                          child: SizedBox(
                                        width: landscapeBoardWidth,
                                        height:
                                            landscapeBoardWidth * boardAspect,
                                        child: board,
                                      )),
                                    ),
                                  )),
                                  if (snakesTable && mySeat != null)
                                    Positioned(
                                        right: 8,
                                        bottom: 8,
                                        child: FloatingActionButton.small(
                                          heroTag: 'find-my-token',
                                          tooltip: LudoStringsScope.translate(context, 'Find my token'),
                                          backgroundColor: palette.surface,
                                          foregroundColor: palette.accent,
                                          onPressed: () {
                                            final progress = snapshot?.pieces
                                                .where((piece) =>
                                                    piece.seat == mySeat)
                                                .map((piece) => piece.progress)
                                                .firstOrNull;
                                            if (progress != null) {
                                              _followMySnakesToken(progress,
                                                  animated: true, force: true);
                                            }
                                          },
                                          child: const Icon(
                                              Icons.my_location_rounded),
                                        )),
                                ])),
                                Expanded(
                                    child: Column(children: [
                                  SizedBox(
                                      height: heroHeight,
                                      child: _PlayerHeroBand(
                                        state: state,
                                        snapshot: snapshot,
                                        mySeat: mySeat,
                                        pulse: _turnPulse,
                                        compact: true,
                                        snakesTable: snakesTable,
                                        moment: _moment,
                                        celebration: _avatarSequence,
                                      )),
                                  const Spacer(),
                                  _PlayerActionRow(
                                    state: state,
                                    snapshot: snapshot,
                                    mySeat: mySeat,
                                    diceKey: _diceKey,
                                    canRoll: canRoll,
                                    legalCount: legalCount,
                                    rolling: _rolling || pendingRoll,
                                    piecesMoving: _piecesMoving,
                                    moment: _moment,
                                    celebration: _avatarSequence,
                                    turnPulse: _turnPulse,
                                    height: landscapeActionHeight,
                                    onEmoji: () => _showEmojiPicker(context),
                                    signature: _signature,
                                    onCheer: _sendEmoji,
                                    onChat: () => _showChatPicker(context),
                                  ),
                                ])),
                              ])),
                            ]);
                          }

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              SizedBox(
                                height: topBarHeight,
                                child: _GameTopBar(
                                  state: state,
                                  snapshot: snapshot,
                                  mySeat: mySeat,
                                  onMenu: () => _showQuitDialog(context, state),
                                  onVoice: () => _showVoiceSheet(context),
                                ),
                              ),
                              SizedBox(height: compact ? 4 : 6),
                              SizedBox(
                                height: heroHeight,
                                child: _PlayerHeroBand(
                                  state: state,
                                  snapshot: snapshot,
                                  mySeat: mySeat,
                                  pulse: _turnPulse,
                                  compact: compact,
                                  snakesTable: snakesTable,
                                  moment: _moment,
                                  celebration: _avatarSequence,
                                ),
                              ),
                              SizedBox(height: boardGap),
                              Expanded(
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                        child: Scrollbar(
                                      controller: _boardScroll,
                                      thumbVisibility: snakesTable,
                                      interactive: snakesTable,
                                      thickness: compact ? 3 : 4,
                                      radius: const Radius.circular(8),
                                      child: SingleChildScrollView(
                                        key: const ValueKey(
                                            'match-board-scroll'),
                                        controller: _boardScroll,
                                        physics: const ClampingScrollPhysics(),
                                        dragStartBehavior: snakesTable
                                            ? DragStartBehavior.down
                                            : DragStartBehavior.start,
                                        padding: snakesTable
                                            ? const EdgeInsets.only(bottom: 8)
                                            : EdgeInsets.only(top: math.max(0.0, (boardSpace-boardHeight)/2)),
                                        child: Center(
                                            child: SizedBox(
                                          width: boardWidth,
                                          height: boardHeight,
                                          // Snakes artwork already includes
                                          // its frame shadow.
                                          child: snakesTable
                                              ? board
                                              : DecoratedBox(
                                                  decoration: BoxDecoration(
                                                    borderRadius:
                                                        BorderRadius.circular(18),
                                                    boxShadow: [
                                                      const BoxShadow(
                                                        color: Colors.black45,
                                                        blurRadius: 22,
                                                        offset: Offset(0, 10),
                                                      ),
                                                      BoxShadow(
                                                        color: palette.accent
                                                            .withAlpha(18),
                                                        blurRadius: 16,
                                                      ),
                                                    ],
                                                  ),
                                                  child: board,
                                                ),
                                        )),
                                      ),
                                    )),
                                    if (snakesTable && mySeat != null)
                                      Positioned(
                                        right: 12,
                                        bottom: 12,
                                        child: Semantics(
                                          button: true,
                                          label: 'Find my token on the board',
                                          child: FloatingActionButton.small(
                                            key:
                                                const ValueKey('find-my-token'),
                                            heroTag: 'find-my-token',
                                            tooltip: LudoStringsScope.translate(context, 'Find my token'),
                                            backgroundColor: palette.surface,
                                            foregroundColor: palette.accent,
                                            onPressed: () {
                                              final progress = snapshot?.pieces
                                                  .where((piece) =>
                                                      piece.seat == mySeat)
                                                  .map(
                                                      (piece) => piece.progress)
                                                  .firstOrNull;
                                              if (progress != null) {
                                                SoundService.tap();
                                                _followMySnakesToken(progress,
                                                    animated: true, force: true);
                                              }
                                            },
                                            child: const Icon(
                                                Icons.my_location_rounded),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              _PlayerActionRow(
                                state: state,
                                snapshot: snapshot,
                                mySeat: mySeat,
                                diceKey: _diceKey,
                                canRoll: canRoll,
                                legalCount: legalCount,
                                rolling: _rolling || pendingRoll,
                                piecesMoving: _piecesMoving,
                                moment: _moment,
                                celebration: _avatarSequence,
                                turnPulse: _turnPulse,
                                height: actionHeight,
                                onEmoji: () => _showEmojiPicker(context),
                                signature: _signature,
                                onCheer: _sendEmoji,
                                onChat: () => _showChatPicker(context),
                              ),
                              const SizedBox(height: 8),
                            ],
                          );
                        },
                      ),
                    ),
                    Positioned.fill(
                        child: SixCelebration(sequence: _sixSequence)),
                    if (_quickBubbleText != null && !_quickBubbleIsEmoji)
                      Positioned(
                        left: 18,
                        right: 18,
                        bottom: MediaQuery.of(context).padding.bottom + 172,
                        child: IgnorePointer(
                          child: _QuickBubble(
                            text: _quickBubbleText!,
                            color: seatColor,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ));
      },
    );
  }

  void _pauseSnakeAutoFollow() {
    _manualSnakeScrollUntil = DateTime.now().add(const Duration(seconds: 3));
    if (_boardScroll.hasClients &&
        _boardScroll.position.isScrollingNotifier.value) {
      _boardScroll.jumpTo(_boardScroll.offset);
    }
  }

  void _followMySnakesToken(int progress,
      {required bool animated, bool force = false}) {
    if (!force &&
        _manualSnakeScrollUntil != null &&
        DateTime.now().isBefore(_manualSnakeScrollUntil!)) return;
    if (!_boardScroll.hasClients) return;
    final position = _boardScroll.position;
    if (position.maxScrollExtent <= 0) return;
    final square = progress.clamp(1, 100);
    final rowFromBottom = (square - 1) ~/ 10;
    final rowFromTop = 9 - rowFromBottom;
    final contentHeight = position.maxScrollExtent + position.viewportDimension;
    final tokenY = contentHeight * (0.15 + ((rowFromTop + 0.5) / 10) * 0.84);
    final target = (tokenY - position.viewportDimension / 2)
        .clamp(0.0, position.maxScrollExtent)
        .toDouble();
    if (animated && !MediaQuery.disableAnimationsOf(context)) {
      _boardScroll.animateTo(
        target,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      _boardScroll.jumpTo(target);
    }
  }

  Future<void> _showFirstMatchGuide(
      BuildContext context, AppState state, bool snakes) async {
    if (!snakes) {
      state.markGameTutorialSeen();
      return showPlayLesson(context);
    }
    state.markSnakesTutorialSeen();
    const steps = [
            (
              Icons.casino_rounded,
              'Roll once',
              'Your token moves automatically.'
            ),
            (
              Icons.stairs_rounded,
              'Climb ladders',
              'Land on the bottom to jump ahead.'
            ),
            (
              Icons.my_location_rounded,
              'Follow your token',
              'The board follows you. Use the target button any time.'
            ),
          ];
    await showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
          decoration: BoxDecoration(
            color: const Color(0xFF32103C),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: goldColor, width: 1.5),
          ),
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.82),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const LocalizedText('Your first Snakes match',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              for (final step in steps)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: goldColor.withAlpha(35),
                    foregroundColor: goldColor,
                    child: Icon(step.$1),
                  ),
                  title: LocalizedText(step.$2,
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w900)),
                  subtitle: LocalizedText(step.$3,
                      style: const TextStyle(color: Colors.white70)),
                ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: const LocalizedText('Let’s play'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  void _showQuickBubble(String text, {bool isEmoji = false, String? sender}) {
    _quickBubbleTimer?.cancel();
    setState(() {
      _quickBubbleText = text;
      _bubbleSequence++;
      _reactionSender = sender;
      _quickBubbleIsEmoji = isEmoji &&
          (tableEmojis.contains(text) || TableCheer.parse(text) != null);
    });
    _quickBubbleTimer = Timer(const Duration(milliseconds: 2200), () {
      if (!mounted) return;
      setState(() {
        _quickBubbleText = null;
        _quickBubbleIsEmoji = false;
      });
    });
  }

  void _showEmojiPicker(BuildContext context) {
    final state = context.read<AppState>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        void send(String emoji) {
          Navigator.pop(sheetContext);
          if (mounted && !state.isSpectator) _sendEmoji(emoji);
        }

        return _GameActionSheet(
          title: 'Cheers',
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              for (final cheer in TableCheer.alwaysAvailable)
                Expanded(child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: CheerButton(
                    cheer: cheer,
                    onTap: () => send(cheer.emoji),
                  ),
                )),
            ]),
            const SizedBox(height: 12),
            GridView.count(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 4,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.15,
              children: [
                for (final emoji in tableEmojis)
                  GestureDetector(
                    onTap: () => send(emoji),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        color: const Color(0xAA250631),
                        border: Border.all(color: const Color(0x55FFD426)),
                      ),
                      child: Text(emoji, style: const TextStyle(fontSize: 30)),
                    ),
                  ),
              ],
            ),
          ]),
        );
      },
    );
  }

  void _showChatPicker(BuildContext context) {
    final state = context.read<AppState>();
    if (!state.canUseChat) {
      _showChatUnlockSheet(context, state);
      return;
    }

    final controller = TextEditingController();
    const quickMessages = tablePhrases;

    void send(BuildContext sheetContext, String raw) {
      final message = raw.trim();
      if (message.isEmpty) return;
      SoundService.tap();
      Navigator.pop(sheetContext);
      state.sendReaction(message, isEmoji: false);
      _showQuickBubble(message);
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final bottom = MediaQuery.of(sheetContext).viewInsets.bottom;
        return Padding(
          padding: EdgeInsets.only(bottom: bottom),
          child: _GameActionSheet(
            title: 'Chat',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Consumer<AppState>(builder: (_, liveState, __) {
                  final unavailable = _voiceUnavailableReason(liveState);
                  final voice = liveState.voiceChat;
                  return GestureDetector(
                    key: const ValueKey('chat-table-voice'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      Navigator.pop(sheetContext);
                      Future.microtask(() {
                        if (mounted) _showVoiceSheet(context);
                      });
                    },
                    child: Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        color: const Color(0xAA250631),
                        border: Border.all(color: const Color(0x88FFD426)),
                      ),
                      child: Row(children: [
                        Icon(
                          voice.joined
                              ? Icons.mic_rounded
                              : Icons.headset_mic_rounded,
                          color: voice.joined ? boardGreen : goldColor,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const LocalizedText('Table Voice',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900)),
                              LocalizedText(
                                voice.joined
                                    ? (voice.muted
                                        ? 'Microphone muted'
                                        : 'Voice on')
                                    : unavailable ??
                                        'Talk with players who join table voice',
                                style: const TextStyle(
                                    color: Colors.white70, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded,
                            color: Colors.white70),
                      ]),
                    ),
                  );
                }),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final message in quickMessages)
                      GestureDetector(
                        onTap: () => send(sheetContext, message),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            color: const Color(0xAA250631),
                            border: Border.all(color: const Color(0x55FFD426)),
                          ),
                          child: LocalizedText(
                            message,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        maxLength: 42,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: LudoStringsScope.translate(context, 'Type message'),
                          hintStyle:
                              TextStyle(color: Colors.white.withAlpha(140)),
                          filled: true,
                          fillColor: const Color(0x88250631),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide:
                                const BorderSide(color: Color(0x55FFD426)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide:
                                const BorderSide(color: goldColor, width: 2),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 9),
                    GestureDetector(
                      onTap: () => send(sheetContext, controller.text),
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [goldColor, amberColor],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: goldColor.withAlpha(90),
                              blurRadius: 12,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.send_rounded,
                          color: Color(0xFF3D1600),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ).whenComplete(controller.dispose);
  }

  String? _voiceUnavailableReason(AppState state) {
    final snapshot = state.lastSnapshot;
    if (state.isSpectator) return 'Only players can join table voice';
    if (snapshot?.status != 'playing')
      return 'Available after the match starts';
    return null;
  }

  void _showVoiceSheet(BuildContext context) {
    SoundService.tap();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Consumer<AppState>(builder: (sheetContext, state, __) {
        final voice = state.voiceChat;
        final snapshot = state.lastSnapshot;
        final unavailable = _voiceUnavailableReason(state);
        final otherHumans = snapshot?.seats.where((seat) =>
            !seat.isBot && seat.playerId != state.playerId).toList() ?? [];
        final names = snapshot?.seats
                .where((seat) =>
                    seat.playerId != state.playerId &&
                    voice.participants.contains(seat.playerId) &&
                    !voice.blockedPlayerIds.contains(seat.playerId))
                .map((seat) => seat.displayName)
                .join(', ') ??
            '';
        return _GameActionSheet(
          title: 'Table Voice',
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const LocalizedText(
                    'Talk with players at this table who join voice. Your microphone starts only when you tap Join.',
                    style: TextStyle(color: Colors.white70)),
                if (unavailable != null) ...[
                  const SizedBox(height: 8),
                  LocalizedText(unavailable, style: const TextStyle(color: goldColor)),
                ],
                const SizedBox(height: 12),
                LocalizedText(
                    voice.joined
                        ? (names.isEmpty
                            ? 'Microphone on. Only you are in voice.'
                            : 'In voice: $names')
                        : 'Voice is off',
                    style: const TextStyle(color: Colors.white)),
                if (voice.error != null) ...[
                  const SizedBox(height: 8),
                  LocalizedText(voice.error!, style: const TextStyle(color: boardRed)),
                ],
                const SizedBox(height: 14),
                if (voice.joined) ...[
                  if (voice.lastReportedPlayerId != null) ...[
                    const LocalizedText('Report received. Thank you for helping keep the table safe.',
                        style: TextStyle(color: boardGreen)),
                    const SizedBox(height: 10),
                  ],
                  _SheetButton(
                      label:
                          voice.muted ? 'Unmute microphone' : 'Mute microphone',
                      color: boardBlue,
                      onTap: () => voice.setMuted(!voice.muted)),
                  const SizedBox(height: 10),
                  for (final player in otherHumans) ...[
                    Row(children: [
                      Expanded(child: LocalizedText(player.displayName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white))),
                      if (voice.blockedPlayerIds.contains(player.playerId))
                        const LocalizedText('Blocked', style: TextStyle(color: Colors.white70))
                      else ...[
                        IconButton(
                          tooltip: voice.mutedPlayerIds.contains(player.playerId)
                              ? 'Unmute ${player.displayName}'
                              : 'Mute ${player.displayName}',
                          icon: Icon(voice.mutedPlayerIds.contains(player.playerId)
                              ? Icons.volume_off : Icons.volume_up,
                              color: Colors.white),
                          onPressed: voice.participants.contains(player.playerId)
                              ? () => voice.setPeerMuted(player.playerId,
                                  !voice.mutedPlayerIds.contains(player.playerId))
                              : null,
                        ),
                        IconButton(
                          tooltip: 'Block ${player.displayName}',
                          icon: const Icon(Icons.block, color: Colors.white),
                          onPressed: () => _confirmVoiceBlock(
                              sheetContext, player.playerId, player.displayName),
                        ),
                        IconButton(
                          tooltip: 'Report ${player.displayName}',
                          icon: const Icon(Icons.flag_outlined, color: Colors.white),
                          onPressed: () => _reportVoicePlayer(
                              sheetContext, player.playerId, player.displayName),
                        ),
                      ],
                    ]),
                  ],
                  if (otherHumans.isNotEmpty) const SizedBox(height: 10),
                  _SheetButton(
                      label: 'Leave voice',
                      color: boardRed,
                      onTap: () => unawaited(voice.leave())),
                ] else if (voice.joining) ...[
                  const Center(child: CircularProgressIndicator()),
                ] else if (unavailable == null) ...[
                  _SheetButton(
                      label: 'Join voice',
                      color: boardGreen,
                      onTap: () async {
                        if (snapshot == null || state.playerId == null) return;
                        final accepted = await _acceptVoiceRules(sheetContext);
                        if (!accepted || !sheetContext.mounted) return;
                        if (state.localMatchActive) {
                          unawaited(voice.joinLocal(playerId: state.playerId!));
                        } else if (state.authToken != null) {
                          unawaited(voice.join(
                              roomId: snapshot.roomId,
                              playerId: state.playerId!,
                              authToken: state.authToken!));
                        }
                      }),
                ],
              ]),
        );
      }),
    );
  }

  Future<bool> _acceptVoiceRules(BuildContext context) async {
    var accepted = false;
    return await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const LocalizedText('Table voice rules'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const LocalizedText('Be respectful. Harassment, hate speech, sexual content, threats, and illegal content are prohibited. You can mute, block, or report another player during a match. Voice is live and is not recorded by the game. Terms: corsairlabs.com/terms'),
            CheckboxListTile(
              value: accepted,
              title: const LocalizedText('I agree to the table voice rules and Terms of Use'),
              onChanged: (value) => setDialogState(() => accepted = value ?? false),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false),
                child: const LocalizedText('Cancel')),
            TextButton(onPressed: accepted
                ? () => Navigator.pop(dialogContext, true) : null,
                child: const LocalizedText('Join voice')),
          ],
        ),
      ),
    ) ?? false;
  }

  Future<void> _confirmVoiceBlock(
      BuildContext context, String playerId, String displayName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: LocalizedText('Block $displayName?'),
        content: const LocalizedText('You will no longer hear or connect to this player in table voice.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: const LocalizedText('Cancel')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true),
              child: const LocalizedText('Block')),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      unawaited(context.read<AppState>().voiceChat.blockPlayer(playerId));
    }
  }

  Future<void> _reportVoicePlayer(
      BuildContext context, String playerId, String displayName) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(title: LocalizedText('Report $displayName'), enabled: false),
          for (final entry in const [
            ('harassment', 'Harassment or bullying'),
            ('hate', 'Hate speech'),
            ('sexual', 'Sexual content'),
            ('other', 'Other harmful behavior'),
          ])
            ListTile(title: LocalizedText(entry.$2),
              onTap: () => Navigator.pop(sheetContext, entry.$1)),
        ],
      )),
    );
    if (reason != null && context.mounted) {
      context.read<AppState>().voiceChat.reportPlayer(playerId, reason);
    }
  }

  void _showChatUnlockSheet(BuildContext context, AppState state) {
    final needsAge = state.age == 0;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return _GameActionSheet(
          title: needsAge ? 'Chat 13+' : 'Chat Locked',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LocalizedText(
                needsAge
                    ? 'Set your age to unlock table chat. Players under 13 can still use emoji.'
                    : 'Table chat is available for players 13 and older. Emoji is still enabled.',
                style: TextStyle(
                  color: Colors.white.withAlpha(220),
                  height: 1.25,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              if (needsAge) ...[
                Row(
                  children: [
                    Expanded(
                      child: _SheetButton(
                        label: 'I am 13+',
                        color: boardGreen,
                        onTap: () {
                          SoundService.tap();
                          state.updateProfile(age: 13);
                          Navigator.pop(sheetContext);
                          Future.microtask(() {
                            if (mounted) _showChatPicker(context);
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SheetButton(
                        label: 'Under 13',
                        color: boardBlue,
                        onTap: () {
                          SoundService.tap();
                          state.updateProfile(age: 12);
                          Navigator.pop(sheetContext);
                          _showQuickBubble('Emoji only account');
                        },
                      ),
                    ),
                  ],
                ),
              ] else ...[
                _SheetButton(
                  label: 'Use Emoji',
                  color: boardBlue,
                  onTap: () {
                    SoundService.tap();
                    Navigator.pop(sheetContext);
                    _showEmojiPicker(context);
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  void _showQuitDialog(BuildContext context, AppState state) {
    if (_quitDialogOpen) return;
    _quitDialogOpen = true;
    SoundService.warning();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF2D0A35),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0x55FFD426)),
        ),
        title: const LocalizedText(
          'Quit Match?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: const LocalizedText(
          'Leaving now will resign this match.',
          style: TextStyle(color: Colors.white60),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const LocalizedText('Stay', style: TextStyle(color: goldColor)),
          ),
          TextButton(
            onPressed: _quitting
                ? null
                : () async {
                    _quitting = true;
                    Navigator.pop(context);
                    state.resign();
                    if (!mounted) return;
                    Navigator.of(context)
                        .pushNamedAndRemoveUntil('/home', (_) => false);
                  },
            child: const LocalizedText('Exit', style: TextStyle(color: boardRed)),
          ),
        ],
      ),
    ).whenComplete(() {
      if (mounted) _quitDialogOpen = false;
    });
  }
}

class _GameActionSheet extends StatelessWidget {
  final String title;
  final Widget child;

  const _GameActionSheet({
    required this.title,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.82),
        margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF4A0B58), Color(0xFF18041F)],
          ),
          border: Border.all(color: goldColor, width: 2),
          boxShadow: const [
            BoxShadow(
              color: Color(0xCC000000),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                LocalizedText(
                  title,
                  style: const TextStyle(
                    color: goldColor,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: const Icon(Icons.close_rounded,
                      color: Colors.white70, size: 24),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(child: SingleChildScrollView(child: child)),
          ],
        ),
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _SheetButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(color, Colors.white, 0.28)!, color],
          ),
          border: Border.all(color: goldColor, width: 1.4),
          boxShadow: const [
            BoxShadow(
              color: Color(0x77000000),
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: LocalizedText(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w900,
            shadows: [Shadow(color: Colors.black87, blurRadius: 3)],
          ),
        ),
      ),
    );
  }
}

class _QuickBubble extends StatelessWidget {
  final String text;
  final Color color;

  const _QuickBubble({
    required this.text,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 360),
      curve: Curves.elasticOut,
      builder: (context, value, child) {
        final scale = 0.70 + value * 0.30;
        return Opacity(
          opacity: value.clamp(0.0, 1.0).toDouble(),
          child: Transform.scale(scale: scale, child: child),
        );
      },
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 280),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(
              colors: [Color(0xF02D0A35), Color(0xF0110618)],
            ),
            border: Border.all(color: color.withAlpha(230), width: 2),
            boxShadow: [
              BoxShadow(
                color: color.withAlpha(100),
                blurRadius: 18,
              ),
              const BoxShadow(
                color: Color(0x99000000),
                blurRadius: 10,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: LocalizedText(
            text,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: 15,
              height: 1.05,
              fontWeight: FontWeight.w900,
              shadows: const [Shadow(color: Colors.black87, blurRadius: 4)],
            ),
          ),
        ),
      ),
    );
  }
}
// Game background

class _GameTopBar extends StatelessWidget {
  final AppState state;
  final GameSnapshot? snapshot;
  final int? mySeat;
  final VoidCallback onMenu;
  final VoidCallback onVoice;
  const _GameTopBar({
    required this.state,
    required this.snapshot,
    required this.mySeat,
    required this.onMenu,
    required this.onVoice,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 390;
        final menuSize = compact ? 36.0 : 42.0;
        return Padding(
          padding:
              EdgeInsets.fromLTRB(compact ? 6 : 10, 2, compact ? 6 : 10, 0),
          child: Row(
            children: [
              GestureDetector(
                onTap: onMenu,
                child: Container(
                  width: menuSize,
                  height: menuSize,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(compact ? 11 : 13),
                    color: MatchStyle.of(context).surface,
                    border:
                        Border.all(color: const Color(0x66FFD426), width: 1.4),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x88000000),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      )
                    ],
                  ),
                  child: Icon(Icons.menu_rounded,
                      color: Colors.white, size: compact ? 21 : 24),
                ),
              ),
              SizedBox(width: compact ? 5 : 8),
              _GameLogo(compact: compact),
              if (!state.isSpectator &&
                  state.canUseChat &&
                  snapshot?.status == 'playing') ...[
                SizedBox(width: compact ? 2 : 5),
                IconButton(
                  tooltip: LudoStringsScope.translate(
                    context,
                    state.voiceChat.joined ? 'Table voice on' : 'Join table voice',
                  ),
                  icon: Icon(
                      state.voiceChat.joined
                          ? (state.voiceChat.muted
                              ? Icons.mic_off_rounded
                              : Icons.mic_rounded)
                          : Icons.headset_mic_rounded,
                      color: state.voiceChat.joined ? boardGreen : Colors.white,
                      size: compact ? 21 : 24),
                  onPressed: onVoice,
                  visualDensity: VisualDensity.compact,
                ),
              ],
              SizedBox(width: compact ? 4 : 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(
                      children: [
                        _CurrencyChip(
                          icon: Icons.monetization_on_rounded,
                          value: state.coins,
                          color: const Color(0xFFFFBA24),
                          compact: compact,
                        ),
                        SizedBox(width: compact ? 4 : 6),
                        _CurrencyChip(
                          icon: Icons.bolt_rounded,
                          value: state.energy,
                          color: const Color(0xFF38C8FF),
                          compact: compact,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GameLogo extends StatelessWidget {
  final bool compact;

  const _GameLogo({required this.compact});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: compact ? 62 : 82,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 1,
            child: Text(
              'Ludo',
              style: TextStyle(
                color: goldColor,
                fontSize: compact ? 20 : 26,
                height: 0.92,
                fontWeight: FontWeight.w900,
                shadows: [
                  Shadow(
                    color: Color(0xFF6B2600),
                    blurRadius: 0,
                    offset: Offset(0, 3),
                  ),
                  Shadow(color: Colors.black, blurRadius: 5),
                ],
              ),
            ),
          ),
          Positioned(
            left: 2,
            top: compact ? 21 : 25,
            child: Text(
              'Cheer',
              style: TextStyle(
                color: Colors.white,
                fontSize: compact ? 20 : 25,
                height: 0.92,
                fontWeight: FontWeight.w900,
                shadows: [
                  Shadow(
                    color: Color(0xFF213083),
                    blurRadius: 0,
                    offset: Offset(0, 3),
                  ),
                  Shadow(color: Colors.black, blurRadius: 5),
                ],
              ),
            ),
          ),
          Positioned(
            right: compact ? -3 : -5,
            top: compact ? 7 : 5,
            child: Transform.rotate(
              angle: -0.38,
              child: DiceWidget(
                value: 5,
                size: compact ? 20 : 25,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CurrencyChip extends StatelessWidget {
  final IconData icon;
  final int value;
  final Color color;
  final bool compact;

  const _CurrencyChip({
    required this.icon,
    required this.value,
    required this.color,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: compact ? 30 : 34,
      constraints: BoxConstraints(minWidth: compact ? 56 : 72),
      padding: EdgeInsets.only(left: 3, right: compact ? 6 : 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: const Color(0xC5140020),
        border: Border.all(color: Colors.white.withAlpha(35), width: 1),
        boxShadow: const [
          BoxShadow(color: Color(0x77000000), blurRadius: 10),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 24 : 28,
            height: compact ? 24 : 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [Colors.white.withAlpha(230), color],
              ),
              boxShadow: [
                BoxShadow(color: color.withAlpha(105), blurRadius: 9)
              ],
            ),
            child: Icon(icon, size: compact ? 15 : 18, color: Colors.white),
          ),
          SizedBox(width: compact ? 5 : 7),
          LocalizedText(
            _shortNumber(value),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w900,
              shadows: [Shadow(color: Colors.black, blurRadius: 3)],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerHeroBand extends StatelessWidget {
  final AppState state;
  final GameSnapshot? snapshot;
  final int? mySeat;
  final AnimationController pulse;
  final bool compact;
  final bool snakesTable;
  final MatchMoment? moment;
  final int celebration;
  const _PlayerHeroBand(
      {required this.state,
      required this.snapshot,
      required this.mySeat,
      required this.pulse,
      required this.compact,
      required this.snakesTable,
      required this.moment,
      required this.celebration});
  @override
  Widget build(BuildContext context) {
    final palette = MatchStyle.of(context);
    final code = state.privateInviteCode;
    if (code != null &&
        !state.localMatchActive &&
        !state.isSpectator &&
        !state.currentMatchIsBot &&
        (snapshot == null || snapshot!.status == 'waiting')) {
      return PrivateRoomInvite(code: code, beta: state.privateRoomsUseBeta);
    }
    final playing = snapshot?.status == 'playing';
    final myTurn = playing && snapshot?.currentTurnSeat == mySeat;
    final active =
        snapshot?.seats.where((s) => s.seat == snapshot?.currentTurnSeat);
    final turn = state.isSpectator
        ? 'Spectating live'
        : !playing
            ? 'Your table'
            : myTurn
                ? 'Your turn'
                : "${active != null && active.isNotEmpty ? state.publicSeatName(active.first) : 'Opponent'}'s turn";
    final ownMoment = moment?.seat == mySeat ? moment : null;
    final helping = myTurn && mySeat != null && snapshot!.isTeam &&
        snapshot!.movingSeat(mySeat!) != mySeat;
    if (playing && (snapshot!.isQuick || snapshot!.isTeam) &&
        snapshot!.seats.any((s) => s.seat.isEven) &&
        snapshot!.seats.any((s) => s.seat.isOdd)) {
      return LudoScoreboard(
        game: snapshot!,
        mySeat: mySeat,
        name: state.publicSeatName,
        turn: helping ? 'Help your ally' : turn,
        clock: snapshot!.isQuick && snapshot!.matchDeadlineAt > 0
            ? _QuickClock(snapshot: snapshot!) : null,
        turnTimer: snapshot!.turnDeadlineAt > 0
            ? _TurnTimerChip(snapshot: snapshot!) : null,
      );
    }
    return AnimatedBuilder(
        animation: snakesTable ? const AlwaysStoppedAnimation(0.5) : pulse,
        builder: (context, _) {
          final glow =
              MediaQuery.disableAnimationsOf(context) ? .5 : pulse.value;
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(colors: palette.panel),
                border: Border.all(
                    color: myTurn ? palette.accent : Colors.white24,
                    width: myTurn ? 1.8 : 1),
                boxShadow: snakesTable
                    ? null
                    : [
                        BoxShadow(
                            color: myTurn
                                ? palette.accent
                                    .withAlpha((25 + glow * 35).round())
                                : Colors.black26,
                            blurRadius: 18,
                            offset: const Offset(0, 5))
                      ]),
            child: Row(children: [
              SizedBox.square(
                  dimension: compact ? 62 : 76,
                  child: ProfileAvatarView(
                      preset: state.avatarPreset,
                      imagePath: state.avatarImagePath,
                      celebration: celebration,
                      mood: ownMoment?.mood ?? AvatarMood.idle)),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Row(children: [
                      Expanded(
                          child: LocalizedText(
                              state.displayName.trim().isEmpty
                                  ? 'Player'
                                  : state.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: compact ? 18 : 22,
                                  fontWeight: FontWeight.w800))),
                      if (snapshot?.isQuick == true && snapshot!.matchDeadlineAt > 0)
                        _QuickClock(snapshot: snapshot!)
                      else if (snapshot?.isTeam == true && mySeat != null)
                        LocalizedText(mySeat!.isEven ? 'Red + Yellow' : 'Blue + Green',
                            style: const TextStyle(color: goldColor,
                                fontSize: 11, fontWeight: FontWeight.w800))
                      else if (code != null && !state.localMatchActive)
                        _InviteCodeChip(code: code, compact: true)
                    ]),
                    const SizedBox(height: 5),
                    Row(children: [
                      Expanded(
                        child: Semantics(
                            liveRegion: true,
                            child: LocalizedText(ownMoment?.label ?? (helping ? 'Help your ally' : turn),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: palette.accent,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700))),
                      ),
                      if (playing && (snapshot?.turnDeadlineAt ?? 0) > 0) ...[
                        const SizedBox(width: 5),
                        _TurnTimerChip(snapshot: snapshot!),
                      ],
                    ]),
                    if (!compact)
                      LocalizedText('${state.rating} rating',
                          style: const TextStyle(
                              color: Colors.white60, fontSize: 12)),
                  ])),
              if (myTurn)
                Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Icon(Icons.play_circle_fill_rounded,
                        color: palette.accent, size: 28)),
            ]),
          );
        });
  }
}

class _QuickClock extends StatelessWidget {
  final GameSnapshot snapshot;
  const _QuickClock({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final remaining = math.max(0, ((snapshot.matchDeadlineAt -
                  DateTime.now().millisecondsSinceEpoch) / 1000).ceil());
    final time = '${remaining ~/ 60}:${(remaining % 60).toString().padLeft(2, '0')}';
    return Semantics(
      label: 'Quick Ludo, $remaining seconds left in the match',
      child: Container(
        key: const ValueKey('quick-match-clock'),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: remaining <= 30 ? boardRed : goldColor,
        ),
        child: LocalizedText('Quick $time',
            style: TextStyle(
              color: remaining <= 30 ? Colors.white : bgDeep,
              fontSize: 12,
              fontWeight: FontWeight.w900,
            )),
      ),
    );
  }
}

class _TurnTimerChip extends StatelessWidget {
  final GameSnapshot snapshot;
  const _TurnTimerChip({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final remaining = math.max(
        0,
        ((snapshot.turnDeadlineAt - DateTime.now().millisecondsSinceEpoch) /
                1000)
            .ceil());
    final urgent = remaining <= 5;
    return Semantics(
      label: '$remaining seconds left in this turn',
      liveRegion: urgent,
      child: Container(
        key: const ValueKey('turn-timer'),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: (urgent ? boardRed : Colors.white).withAlpha(28),
          border: Border.all(color: urgent ? boardRed : Colors.white24),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.timer_outlined,
              size: 11,
              color: urgent ? const Color(0xFFFF8A80) : Colors.white70),
          const SizedBox(width: 3),
          LocalizedText('${remaining}s',
              style: TextStyle(
                  color: urgent ? const Color(0xFFFF8A80) : Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.w900)),
        ]),
      ),
    );
  }
}

class _InviteCodeChip extends StatelessWidget {
  final String code;
  final bool compact;

  const _InviteCodeChip({
    required this.code,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: compact ? 20 : 23,
      padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: const Color(0xAA140020),
        border: Border.all(color: goldColor.withAlpha(190), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.vpn_key_rounded,
              color: goldColor, size: compact ? 12 : 14),
          const SizedBox(width: 4),
          LocalizedText(
            'Code $code',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w900,
              shadows: const [Shadow(color: Colors.black, blurRadius: 3)],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerActionRow extends StatelessWidget {
  final AppState state;
  final GameSnapshot? snapshot;
  final int? mySeat;
  final GlobalKey<DiceWidgetState> diceKey;
  final bool canRoll;
  final int legalCount;
  final bool rolling;
  final bool piecesMoving;
  final MatchMoment? moment;
  final int celebration;
  final AnimationController turnPulse;
  final double height;
  final VoidCallback onEmoji;
  final TableCheer? signature;
  final ValueChanged<String> onCheer;
  final VoidCallback onChat;

  const _PlayerActionRow({
    required this.state,
    required this.snapshot,
    required this.mySeat,
    required this.diceKey,
    required this.canRoll,
    required this.legalCount,
    required this.rolling,
    required this.piecesMoving,
    required this.moment,
    required this.celebration,
    required this.turnPulse,
    required this.height,
    required this.onEmoji,
    required this.signature,
    required this.onCheer,
    required this.onChat,
  });

  @override
  Widget build(BuildContext context) {
    final seat = mySeat ?? 0;
    final seatColor = AppColors.seatColor(seat);
    final waitingForPlayers = snapshot?.status == 'waiting';
    final isMyTurn = snapshot?.currentTurnSeat == mySeat;
    final hasDice = (snapshot?.diceValue ?? 0) > 0;
    final showMove = snapshot?.status == 'playing' &&
        hasDice &&
        legalCount > 0 &&
        isMyTurn &&
        !rolling &&
        !piecesMoving;
    final snakesTable = snapshot?.mode == AppState.snakesLaddersMode;
    // Snakes has one token, and a single legal Ludo move is unambiguous. When
    // several tokens can move, only an explicit choice on the board or in
    // the move options should resolve the turn.
    final canQuickMove = showMove && (snakesTable || legalCount == 1);
    final canFillBots = waitingForPlayers &&
        state.privateInviteCode != null &&
        state.isRoomConnected &&
        mySeat == 0 &&
        (snapshot?.seats.where((seat) => !seat.isBot).length ?? 0) >= 2 &&
        (snapshot?.mode == 'classic_4p' ||
            snapshot?.mode == 'rush_4p' ||
            snapshot?.isTeam == true ||
            snakesTable);
    final enabled = canRoll || canQuickMove || canFillBots;
    final action = canFillBots
        ? state.fillPrivateBots
        : (canQuickMove
            ? state.moveBestPiece
            : (canRoll ? state.rollDice : null));
    final actionLabel = state.isSpectator
        ? 'Watching live'
        : snapshot == null
            ? 'Connecting...'
            : waitingForPlayers
                ? (canFillBots ? 'Start with Bots' : 'Waiting for players')
                : snapshot?.status == 'finished'
                    ? 'Match complete'
                    : piecesMoving
                    ? 'Moving...'
                    : rolling
                        ? 'Rolling'
                        : showMove
                            ? canQuickMove
                                ? 'Move token'
                                : 'Choose a token'
                            : canRoll
                                ? 'Tap to Roll'
                                : isMyTurn
                                    ? 'Choose a token'
                                    : 'Waiting for turn';
    final opponents =
        snapshot?.seats.where((s) => s.seat != mySeat).toList() ?? const [];
    final previews = showMove && !snakesTable && !state.isSpectator
        ? LudoLanding.choices(snapshot, mySeat)
        : const <LudoLanding>[];

    final palette = MatchStyle.of(context);
    return Container(
      width: double.infinity,
      height: height,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Column(children: [
        if (previews.isNotEmpty)
          SizedBox(
            height: 40,
            child: LudoMoveChoices(moves: previews, onMove: state.movePiece),
          )
        else if (opponents.isNotEmpty)
          SizedBox(
              height: 40,
              child: _OpponentDock(
                  seats: opponents,
                  state: state,
                  activeSeat: snapshot?.status == 'playing'
                      ? snapshot?.currentTurnSeat
                      : null,
                  moment: moment,
                  celebration: celebration,
                  compact: true)),
        const SizedBox(height: 5),
        Expanded(child: LayoutBuilder(builder: (context, box) {
          final diceSize = math.min(96.0, math.max(36.0, box.maxHeight - 39));
          return Row(children: [
            SizedBox(
                width: 48,
                child: FittedBox(fit: BoxFit.scaleDown, child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                          tooltip: LudoStringsScope.translate(context, 'Emoji'),
                          onPressed: state.isSpectator ? null : onEmoji,
                          style: IconButton.styleFrom(
                              backgroundColor: palette.surface,
                              foregroundColor: palette.accent),
                          icon: const Icon(Icons.mood_rounded)),
                      const SizedBox(height: 4),
                      IconButton(
                          tooltip: LudoStringsScope.translate(context, 'Chat'),
                          onPressed: state.isSpectator ? null : onChat,
                          style: IconButton.styleFrom(
                              backgroundColor: palette.surface,
                              foregroundColor: palette.accent),
                          icon: const Icon(Icons.chat_bubble_outline_rounded)),
                    ]))),
            const SizedBox(width: 8),
            Expanded(
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                  _DiceActionButton(
                      diceKey: diceKey,
                      value: state.lastRollValue > 0
                          ? diceKey.currentState?.displayValue
                          : snapshot?.diceValue,
                      enabled: enabled,
                      moving: canQuickMove,
                      color: seatColor,
                      pulse: turnPulse,
                      size: diceSize,
                      skin: state.diceSkin,
                      onTap: action),
                  const SizedBox(height: 5),
                  if (showMove && !canQuickMove)
                    const SizedBox(
                      height: 32,
                      child: FittedBox(fit: BoxFit.scaleDown,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.touch_app_rounded, color: goldColor, size: 20),
                          SizedBox(width: 4),
                          LocalizedText('Choose a token', style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                        ]),
                      ),
                    )
                  else
                  SizedBox(
                      height: 32,
                      width: double.infinity,
                      child: Semantics(
                          button: true,
                          enabled: enabled,
                          child: GestureDetector(
                              onTap: action,
                              child: Container(
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                      gradient:
                                          LinearGradient(colors: palette.panel),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                          color: palette.accent
                                              .withAlpha(enabled ? 200 : 70))),
                                  child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8),
                                          child: LocalizedText(actionLabel,
                                              style: TextStyle(
                                                  color: enabled
                                                      ? Colors.white
                                                      : Colors.white60,
                                                  fontSize: 15,
                                                  fontWeight:
                                                      FontWeight.w800)))))))),
                ])),
            const SizedBox(width: 8),
            SizedBox(
                width: 82,
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: state.isSpectator
                        ? const Icon(Icons.visibility_rounded,
                            color: Colors.white70, size: 30)
                        : Column(mainAxisSize: MainAxisSize.min, children: [
                            if (signature != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 7),
                                child: CheerButton(
                                  key: ValueKey(signature!),
                                  cheer: signature!,
                                  signature: true,
                                  onTap: () => onCheer(signature!.emoji),
                                ),
                              ),
                            _AutoRollChip(
                              enabled: state.autoRollEnabled,
                              compact: true,
                              onChanged: state.setAutoRollEnabled,
                            ),
                          ]))),
          ]);
        })),
      ]),
    );
  }
}

class _OpponentDock extends StatelessWidget {
  final List<SeatState> seats;
  final AppState state;
  final int? activeSeat;
  final MatchMoment? moment;
  final int celebration;
  final bool compact;

  const _OpponentDock({
    required this.seats,
    required this.state,
    required this.activeSeat,
    required this.moment,
    required this.celebration,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (int i = 0; i < seats.length; i++) ...[
          Expanded(
            child: _OpponentChip(
              seat: seats[i],
              state: state,
              active: seats[i].seat == activeSeat,
              mood: moment?.seat == seats[i].seat
                  ? moment!.mood
                  : AvatarMood.idle,
              celebration: celebration,
              compact: true,
              dense: compact,
            ),
          ),
          if (i != seats.length - 1) SizedBox(width: compact ? 5 : 7),
        ],
      ],
    );
  }
}

class _OpponentChip extends StatelessWidget {
  final SeatState seat;
  final AppState state;
  final bool active;
  final bool compact;
  final bool dense;
  final AvatarMood mood;
  final int celebration;

  const _OpponentChip({
    required this.seat,
    required this.state,
    required this.active,
    required this.compact,
    this.dense = false,
    this.mood = AvatarMood.idle,
    this.celebration = 0,
  });

  @override
  Widget build(BuildContext context) {
    final color = AppColors.seatColor(seat.seat);
    final name = state.publicSeatName(seat);
    final ally = state.lastSnapshot?.isTeam == true &&
        state.mySeat != null && state.lastSnapshot!.sameSide(seat.seat, state.mySeat!);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      height: dense ? 36 : (compact ? 43 : 50),
      padding: EdgeInsets.fromLTRB(
        dense ? 4 : 5,
        dense ? 3 : (compact ? 4 : 5),
        dense ? 5 : 8,
        dense ? 3 : (compact ? 4 : 5),
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          colors: [
            Color.lerp(color, Colors.black, 0.25)!.withAlpha(224),
            const Color(0xDD12051C),
          ],
        ),
        border: Border.all(
          color: active ? goldColor : Colors.white.withAlpha(72),
          width: active ? 1.8 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: active ? color.withAlpha(120) : const Color(0x88000000),
            blurRadius: active ? 13 : 7,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: dense ? 27 : (compact ? 31 : 37),
            height: dense ? 27 : (compact ? 31 : 37),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [Colors.white.withAlpha(230), color],
              ),
              border: Border.all(color: goldColor, width: 1.4),
            ),
            child: seat.isBot
                ? const Icon(Icons.smart_toy_rounded, size: 18, color: bgDeep)
                : ProfileAvatarView(
                    preset: 12 + seat.seat,
                    mood: mood,
                    celebration: celebration,
                  ),
          ),
          SizedBox(width: dense ? 4 : 6),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LocalizedText(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: dense ? 10 : (compact ? 11 : 13),
                    height: 1,
                    fontWeight: FontWeight.w900,
                    shadows: const [Shadow(color: Colors.black, blurRadius: 3)],
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(
                        !seat.connected
                            ? Icons.wifi_off_rounded
                            : ally
                                ? Icons.group_rounded
                                : active
                                    ? Icons.play_arrow_rounded
                                    : Icons.circle_outlined,
                        color: seat.connected ? goldColor : Colors.white54,
                        size: 14),
                    const SizedBox(width: 3),
                    Flexible(
                        child: LocalizedText(
                      !seat.connected
                          ? 'Reconnecting'
                          : ally
                              ? 'Ally'
                              : active
                                  ? 'Playing'
                                  : 'Waiting',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: seat.connected ? goldColor : Colors.white54,
                        fontSize: dense ? 9 : (compact ? 10 : 12),
                        height: 1,
                        fontWeight: FontWeight.w900,
                        shadows: const [
                          Shadow(color: Colors.black, blurRadius: 3)
                        ],
                      ),
                    )),
                  ],
                ),
              ],
            ),
          ),
          if (seat.isBot &&
              state.localMatchActive &&
              state.lastSnapshot?.mode != AppState.snakesLaddersMode &&
              state.lastSnapshot?.seats.length == 2)
            Container(
              constraints: const BoxConstraints(maxWidth: 100),
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: goldColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: LocalizedText(
                  state.matchDifficultyLabel,
                  style: const TextStyle(
                    color: bgDeep,
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DiceActionButton extends StatelessWidget {
  final GlobalKey<DiceWidgetState> diceKey;
  final int? value;
  final bool enabled;
  final bool moving;
  final Color color;
  final AnimationController pulse;
  final double size;
  final String skin;
  final VoidCallback? onTap;

  const _DiceActionButton({
    required this.diceKey,
    required this.value,
    required this.enabled,
    required this.moving,
    required this.color,
    required this.pulse,
    required this.skin,
    this.size = 66,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: pulse,
      builder: (_, __) {
        final glow = enabled
            ? (MediaQuery.disableAnimationsOf(context)
                ? .5
                : (0.45 + pulse.value * 0.55))
            : 0.0;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: SweepGradient(
                      colors: [
                        MatchStyle.of(context).accent,
                        color.withAlpha(210),
                        const Color(0xFFFFF6AE),
                        MatchStyle.of(context).accent,
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: goldColor.withAlpha((120 + glow * 100).round()),
                        blurRadius: enabled ? size * 0.24 : size * 0.12,
                      ),
                      const BoxShadow(
                        color: Color(0xBB000000),
                        blurRadius: 16,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: size * 0.82,
                  height: size * 0.82,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: MatchStyle.of(context).panel,
                    ),
                    border: Border.all(
                      color: enabled ? const Color(0xFFFFF0A0) : Colors.white,
                      width: size * 0.035,
                    ),
                  ),
                ),
                DiceWidget(
                    key: diceKey, value: value, size: size * 0.72, skin: skin),
                if (moving)
                  Positioned(
                    right: size * 0.14,
                    bottom: size * 0.12,
                    child: Container(
                      width: size * 0.23,
                      height: size * 0.23,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withAlpha(145),
                        border: Border.all(
                            color: Colors.white.withAlpha(200), width: 1),
                      ),
                      child: Icon(Icons.touch_app_rounded,
                          color: Colors.white, size: size * 0.15),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AutoRollChip extends StatelessWidget {
  final bool enabled;
  final bool compact;
  final ValueChanged<bool> onChanged;

  const _AutoRollChip({
    required this.enabled,
    required this.compact,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Auto roll',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!enabled),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: compact ? 94 : 108,
          height: compact ? 30 : 34,
          padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              colors: enabled
                  ? const [Color(0xFF51EA6A), Color(0xFF168E36)]
                  : const [Color(0xFF54205D), Color(0xFF21062B)],
            ),
            border: Border.all(
              color: enabled ? const Color(0xFFFFFFAA) : goldColor,
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: (enabled ? boardGreen : Colors.black).withAlpha(95),
                blurRadius: 10,
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: LocalizedText(
                  'Auto',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 11 : 12,
                    fontWeight: FontWeight.w900,
                    shadows: const [
                      Shadow(color: Colors.black, blurRadius: 3),
                    ],
                  ),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: compact ? 33 : 38,
                height: compact ? 18 : 20,
                padding: const EdgeInsets.all(2),
                alignment:
                    enabled ? Alignment.centerRight : Alignment.centerLeft,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: const Color(0xAA140020),
                ),
                child: Container(
                  width: compact ? 14 : 16,
                  height: compact ? 14 : 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: enabled ? goldColor : Colors.white70,
                    boxShadow: const [
                      BoxShadow(color: Color(0x99000000), blurRadius: 4),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
