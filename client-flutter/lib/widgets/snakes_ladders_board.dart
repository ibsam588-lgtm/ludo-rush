import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import '../models/game_snapshot.dart';
import '../theme/app_theme.dart';
import 'adventure_board_art.dart';
import 'board_motion.dart';
import '../data/token_style.dart';
import 'token_art.dart';

const _snakesTitlePlaqueAsset =
    'assets/images/rush/rush_snakes_ladders_title_plaque_mobile_v1.png';

const _boardWidthFraction = 0.965;

// The artwork is exported from the original painter on a 400×430 canvas,
// with a centered 386×386 board and room for its frame and shadow.
const _artworkWidthToBoard = 400.0 / 386.0;
const _artworkHeightToBoard = 430.0 / 386.0;

String _boardArtworkAsset(String theme, {bool thumbnail = false}) =>
    'assets/images/snakes_boards/$theme${thumbnail ? '_thumb' : ''}.webp';

const _snakePieceAssets = [
  'assets/images/rush/rush_goti_red_mobile_v1.png',
  'assets/images/rush/rush_goti_blue_mobile_v1.png',
  'assets/images/rush/rush_goti_yellow_mobile_v1.png',
  'assets/images/rush/rush_goti_green_mobile_v1.png',
];

const _snakeFrameAssets = {
  'carnival': 'assets/images/rush/rush_snakes_frame_carnival_mobile_v1.jpg',
  'royal': 'assets/images/rush/rush_snakes_frame_royal_mobile_v1.jpg',
  'neon': 'assets/images/rush/rush_snakes_frame_neon_mobile_v1.jpg',
  'classic': 'assets/images/rush/rush_snakes_frame_classic_mobile_v1.jpg',
  'jungle': 'assets/images/rush/rush_snakes_frame_jungle_mobile_v1.webp',
};

String _normalizedBoardTheme(String value) {
  final normalized = value.trim().toLowerCase();
  return _snakeFrameAssets.containsKey(normalized) ||
          AdventureBoardArt.themes.containsKey(normalized)
      ? normalized
      : 'carnival';
}

class SnakesBoardThumbnail extends StatelessWidget {
  final String theme;

  const SnakesBoardThumbnail({super.key, required this.theme});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      _boardArtworkAsset(_normalizedBoardTheme(theme), thumbnail: true),
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
  }
}

class SnakesLaddersBoard extends StatefulWidget {
  final GameSnapshot? snapshot;
  final int? mySeat;
  final String boardTheme;
  final TokenStyle tokenStyle;
  final bool showTitle;
  final bool showPieces;
  final bool animate;
  final ValueChanged<bool>? onMotionChanged;
  final VoidCallback? onUserTouch;
  final void Function(String pieceId) onPieceTap;

  const SnakesLaddersBoard({
    super.key,
    required this.snapshot,
    required this.mySeat,
    this.boardTheme = 'carnival',
    this.tokenStyle = TokenStyle.classic,
    this.showTitle = true,
    this.showPieces = true,
    this.animate = true,
    this.onMotionChanged,
    this.onUserTouch,
    required this.onPieceTap,
  });

  @override
  State<SnakesLaddersBoard> createState() => _SnakesLaddersBoardState();
}

class _SnakesLaddersBoardState extends State<SnakesLaddersBoard>
    with TickerProviderStateMixin {
  // Share the small sprites across previews and matches. Full board images
  // are owned by the visible board so visiting themes doesn't grow this cache.
  static final Map<String, Future<ui.Image?>> _decodedAssets = {};
  late final AnimationController _pulse;
  final List<_SnakeHit> _hits = [];
  AssetBundle? _artworkBundle;
  String? _loadedArtworkTheme;
  ui.Image? _boardArtwork;
  ui.Image? _titlePlaque;
  ui.Image? _frameImage;
  Map<int, ui.Image> _pieceImages = const {};

  late final BoardMotion _motion = BoardMotion(this)
    ..addListener(_reportMotion);
  bool _busy = false;
  bool _reduceMotion = false;
  int? _tapPointer;
  Offset? _tapStart;
  bool _tapDragged = false;

  void _syncPulse() {
    final snapshot = widget.snapshot;
    final hasChoice = widget.animate &&
        !_reduceMotion &&
        snapshot?.status == 'playing' &&
        snapshot?.currentTurnSeat == widget.mySeat &&
        (snapshot?.availableMoves.isNotEmpty ?? false);
    if (hasChoice) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else if (_pulse.isAnimating || _pulse.value != 0) {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_tapPointer != null) {
      _tapDragged = true;
      return;
    }
    widget.onUserTouch?.call();
    _tapPointer = event.pointer;
    _tapStart = event.localPosition;
    _tapDragged = false;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _tapPointer || _tapStart == null) return;
    if ((event.localPosition - _tapStart!).distanceSquared > 144) {
      _tapDragged = true;
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    if (event.pointer != _tapPointer) return;
    final wasTap = !_tapDragged &&
        _tapStart != null &&
        (event.localPosition - _tapStart!).distanceSquared <= 144;
    _tapPointer = null;
    _tapStart = null;
    _tapDragged = false;
    if (wasTap) _handleTap(event.localPosition);
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (event.pointer != _tapPointer) return;
    _tapPointer = null;
    _tapStart = null;
    _tapDragged = false;
  }

  void _reportMotion() {
    final busy = _motion.isMoving;
    if (busy == _busy) return;
    _busy = busy;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onMotionChanged?.call(_motion.isMoving);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    if (_artworkBundle != bundle) {
      _artworkBundle = bundle;
      _loadArtwork();
    }
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      _motion.clear();
      _reportMotion();
    }
    _syncPulse();
  }

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 820),
    );
    _syncPulse();
    _loadSprites();
  }

  @override
  void dispose() {
    _motion.dispose();
    _pulse.dispose();
    _boardArtwork?.dispose();
    _titlePlaque?.dispose();
    _frameImage?.dispose();
    for (final image in _pieceImages.values) {
      image.dispose();
    }
    super.dispose();
  }

  Future<void> _loadSprites() async {
    final showTitle = widget.showTitle;
    final showPieces = widget.showPieces;
    final images = await Future.wait([
      if (showTitle) _loadImage(_snakesTitlePlaqueAsset),
      if (showPieces) for (final asset in _snakePieceAssets) _loadImage(asset),
    ]);
    final title = showTitle ? images.first : null;
    final pieces = <int, ui.Image>{};
    if (showPieces) {
      for (var i = 0; i < _snakePieceAssets.length; i++) {
        final image = images[i + (showTitle ? 1 : 0)];
        if (image != null) pieces[i] = image;
      }
    }
    if (!mounted ||
        widget.showTitle != showTitle ||
        widget.showPieces != showPieces) {
      title?.dispose();
      for (final image in pieces.values) {
        image.dispose();
      }
      return;
    }
    setState(() {
      _titlePlaque?.dispose();
      for (final image in _pieceImages.values) {
        image.dispose();
      }
      _titlePlaque = title;
      _pieceImages = pieces;
    });
  }

  @override
  void didUpdateWidget(covariant SnakesLaddersBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion.update(oldWidget.snapshot, widget.snapshot,
        animate: widget.animate && !_reduceMotion);
    _reportMotion();
    if (_normalizedBoardTheme(oldWidget.boardTheme) !=
        _normalizedBoardTheme(widget.boardTheme)) {
      _loadArtwork();
    }
    if (oldWidget.showTitle != widget.showTitle ||
        oldWidget.showPieces != widget.showPieces) {
      _loadSprites();
    }
    _syncPulse();
  }

  Future<void> _loadArtwork() async {
    final theme = _normalizedBoardTheme(widget.boardTheme);
    final bundle = _artworkBundle!;
    final artwork = await _decodeImage(bundle, _boardArtworkAsset(theme));
    // Keep the game playable if a bundled background can't be decoded.
    final fallbackAsset = artwork == null ? _snakeFrameAssets[theme] : null;
    final frame = fallbackAsset == null ? null : await _loadImage(fallbackAsset);
    if (!mounted ||
        _artworkBundle != bundle ||
        _normalizedBoardTheme(widget.boardTheme) != theme) {
      artwork?.dispose();
      frame?.dispose();
      return;
    }
    setState(() {
      _boardArtwork?.dispose();
      _frameImage?.dispose();
      _loadedArtworkTheme = theme;
      _boardArtwork = artwork;
      _frameImage = frame;
    });
  }

  Future<ui.Image?> _loadImage(String asset) async {
    final image = await _decodedAssets.putIfAbsent(
      asset,
      () => _decodeImage(rootBundle, asset),
    );
    return image?.clone();
  }

  static Future<ui.Image?> _decodeImage(AssetBundle bundle, String asset) async {
    try {
      final data = await bundle.load(asset);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  void _handleTap(Offset pos) {
    if (_motion.isMoving) return;
    _SnakeHit? best;
    var bestDistance = double.infinity;
    for (final hit in _hits) {
      if (!hit.legal) continue;
      final distance = (hit.center - pos).distance;
      if (distance < hit.radius * 2.7 && distance < bestDistance) {
        best = hit;
        bestDistance = distance;
      }
    }
    if (best != null) widget.onPieceTap(best.pieceId);
  }

  @override
  Widget build(BuildContext context) {
    final myProgress = widget.snapshot?.pieces
        .where((piece) => piece.seat == widget.mySeat)
        .map((piece) => piece.progress)
        .firstOrNull;
    return Semantics(
      container: true,
      label: 'Snakes and Ladders board',
      value: myProgress == null
          ? 'Live board'
          : 'Your token is on square $myProgress',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: _onPointerUp,
        onPointerCancel: _onPointerCancel,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                painter: _createPainter(piecesLayer: false),
              ),
            ),
            RepaintBoundary(
              child: AnimatedBuilder(
                animation: Listenable.merge([_pulse, _motion]),
                builder: (_, __) => CustomPaint(
                  painter: _createPainter(piecesLayer: true),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  _SnakesLaddersPainter _createPainter({required bool piecesLayer}) =>
      _SnakesLaddersPainter(
        motion: _motion,
        motionRevision: _motion.revision,
        snapshot: widget.snapshot,
        mySeat: widget.mySeat,
        pulse: _pulse.value,
        hits: _hits,
        artworkReady: _loadedArtworkTheme ==
            _normalizedBoardTheme(widget.boardTheme),
        boardArtwork: _boardArtwork,
        titlePlaque: _titlePlaque,
        frameImage: _frameImage,
        pieceImages: _pieceImages,
        boardTheme: widget.boardTheme,
        tokenStyle: widget.tokenStyle,
        showTitle: widget.showTitle,
        showPieces: widget.showPieces,
        piecesLayer: piecesLayer,
      );
}

class _SnakeHit {
  final String pieceId;
  final Offset center;
  final double radius;
  final bool legal;

  const _SnakeHit(this.pieceId, this.center, this.radius, this.legal);
}

class _PieceDraw {
  final PieceState piece;
  final Offset center;
  final int index;
  final int total;

  const _PieceDraw({
    required this.piece,
    required this.center,
    required this.index,
    required this.total,
  });
}

class _SnakeSample {
  final Offset point;
  final Offset tangent;
  final Offset normal;
  final double radius;

  const _SnakeSample({
    required this.point,
    required this.tangent,
    required this.normal,
    required this.radius,
  });
}

class _SnakesLaddersPainter extends CustomPainter {
  final BoardMotion motion;
  final int motionRevision;
  static const Map<int, int> ladders = {
    6: 26,
    23: 37,
    48: 68,
    65: 85,
    79: 99,
  };

  static const Map<int, int> snakes = {
    47: 13,
    57: 35,
    84: 64,
    93: 68,
  };

  static const Map<int, Color> _coloredCells = {
    100: boardRed,
    97: boardBlue,
    94: boardGreen,
    90: boardRed,
    79: boardPurple,
    67: boardRed,
    60: boardBlue,
    49: boardPurple,
    36: boardGreen,
    25: boardBlue,
    20: boardRed,
    9: boardPurple,
  };

  static const Set<int> _starCells = {
    97,
    94,
    90,
    79,
    67,
    49,
    36,
    25,
    20,
    9,
  };

  static const List<Color> _seatColors = [
    boardRed,
    boardBlue,
    boardYellow,
    boardGreen,
  ];

  final GameSnapshot? snapshot;
  final int? mySeat;
  final double pulse;
  final List<_SnakeHit> hits;
  final bool artworkReady;
  final ui.Image? boardArtwork;
  final ui.Image? titlePlaque;
  final ui.Image? frameImage;
  final Map<int, ui.Image> pieceImages;
  final String boardTheme;
  final TokenStyle tokenStyle;
  final bool showTitle;
  final bool showPieces;
  final bool piecesLayer;

  _SnakesLaddersPainter({
    required this.motion,
    required this.motionRevision,
    required this.snapshot,
    required this.mySeat,
    required this.pulse,
    required this.hits,
    required this.artworkReady,
    required this.boardArtwork,
    required this.titlePlaque,
    required this.frameImage,
    required this.pieceImages,
    required this.boardTheme,
    required this.tokenStyle,
    required this.showTitle,
    required this.showPieces,
    required this.piecesLayer,
  });

  String get _theme => _normalizedBoardTheme(boardTheme);
  AdventureBoardArt? get _adventure => AdventureBoardArt.forTheme(_theme);

  List<Color> get _shellColors {
    if (_adventure != null) return _adventure!.shell;
    switch (_theme) {
      case 'royal':
        return const [Color(0xFFFFF8C9), Color(0xFFD69BFF), Color(0xFF4B1688)];
      case 'neon':
        return const [Color(0xFFB9FFFF), Color(0xFFFF4CE2), Color(0xFF160051)];
      case 'classic':
        return const [Color(0xFFFFF8D6), Color(0xFFFFC448), Color(0xFF7D430E)];
      case 'jungle':
        return const [Color(0xFFFFF4C8), Color(0xFF36B86A), Color(0xFF0E4D35)];
      case 'carnival':
      default:
        return const [Color(0xFFFFF7A6), Color(0xFFFFB61C), Color(0xFF713100)];
    }
  }

  Color get _innerShellColor {
    if (_adventure != null) return _adventure!.nests.last;
    switch (_theme) {
      case 'royal':
        return const Color(0xFFFFECFF);
      case 'neon':
        return const Color(0xFFF2FBFF);
      case 'classic':
        return const Color(0xFFFFF5D6);
      case 'jungle':
        return const Color(0xFFFFF4CF);
      case 'carnival':
      default:
        return const Color(0xFFFFF1C4);
    }
  }

  Color get _gridColor {
    if (_adventure != null) return _adventure!.accent.withAlpha(70);
    switch (_theme) {
      case 'royal':
        return const Color(0xD18F58C9);
      case 'neon':
        return const Color(0xD129BFFF);
      case 'classic':
        return const Color(0xD6BE8A25);
      case 'jungle':
        return const Color(0xD5997425);
      case 'carnival':
      default:
        return const Color(0xD9D8A115);
    }
  }

  Color get _outerGridColor {
    if (_adventure != null) return _adventure!.accent;
    switch (_theme) {
      case 'royal':
        return const Color(0xFFE7B7FF);
      case 'neon':
        return const Color(0xFF15DFFF);
      case 'classic':
        return const Color(0xFFB77B1A);
      case 'jungle':
        return const Color(0xFF2D9F67);
      case 'carnival':
      default:
        return const Color(0xFFE5A716);
    }
  }

  List<Color> _plainCellColors(int number) {
    final even = (number + ((number - 1) ~/ 10)).isEven;
    if (_adventure != null)
      return even ? _adventure!.tiles : _adventure!.tiles.reversed.toList();
    switch (_theme) {
      case 'royal':
        return even
            ? const [Color(0xFFFFFAE8), Color(0xFFE8D3FF)]
            : const [Color(0xFFFFF2C2), Color(0xFFD8B8F6)];
      case 'neon':
        return even
            ? const [Color(0xFF09244A), Color(0xFF07142F)]
            : const [Color(0xFF2B0C4D), Color(0xFF130727)];
      case 'classic':
        return even
            ? const [Color(0xFFFFF8DD), Color(0xFFEAD39D)]
            : const [Color(0xFFF4E4BB), Color(0xFFD8B978)];
      case 'jungle':
        return even
            ? const [Color(0xFFE8E0B9), Color(0xFFC6C68C)]
            : const [Color(0xFFD4D19B), Color(0xFFAFC17B)];
      case 'carnival':
      default:
        return even
            ? const [Color(0xFFFFFDF0), Color(0xFFFFF0C7)]
            : const [Color(0xFFFFF9E6), Color(0xFFFFEAB1)];
    }
  }

  List<Color> get _snakePalette {
    if (_adventure != null) return _adventure!.snakes;
    switch (_theme) {
      case 'royal':
        return const [
          Color(0xFFFF873D),
          Color(0xFFB85CFF),
          Color(0xFF54DD78),
          Color(0xFF33B9FF),
        ];
      case 'neon':
        return const [
          Color(0xFFFF7A00),
          Color(0xFFFF4CFF),
          Color(0xFF79FF35),
          Color(0xFF20F0FF),
        ];
      case 'classic':
        return const [
          Color(0xFFFF8122),
          Color(0xFFB15CE0),
          Color(0xFF53C846),
          Color(0xFF2AA8EA),
        ];
      case 'jungle':
        return const [
          Color(0xFF2E9F4D),
          Color(0xFF16A4A2),
          Color(0xFFD78A24),
          Color(0xFF9A4F2D),
        ];
      case 'carnival':
      default:
        return const [
          boardOrange,
          boardPurple,
          Color(0xFF56D82D),
          Color(0xFF22B7FF),
        ];
    }
  }

  String get _themeLabel {
    if (_adventure != null) return _adventure!.label;
    switch (_theme) {
      case 'royal':
        return 'ROYAL COURT';
      case 'neon':
        return 'NEON CIRCUIT';
      case 'classic':
        return 'CLASSIC TABLE';
      case 'jungle':
        return 'JUNGLE TEMPLE';
      case 'carnival':
      default:
        return 'CARNIVAL';
    }
  }

  List<Color> get _titleColors {
    if (_adventure != null) return _adventure!.shell.reversed.toList();
    switch (_theme) {
      case 'royal':
        return const [Color(0xFF39106E), Color(0xFF9228BC), Color(0xFF250847)];
      case 'neon':
        return const [Color(0xFF07152F), Color(0xFF173C78), Color(0xFF09051D)];
      case 'classic':
        return const [Color(0xFF7B4219), Color(0xFFBE7A31), Color(0xFF4B260F)];
      case 'jungle':
        return const [Color(0xFF0B4A35), Color(0xFF278A52), Color(0xFF073224)];
      case 'carnival':
      default:
        return const [Color(0xFFFF36B8), Color(0xFF8F146D), Color(0xFF5B0B7F)];
    }
  }

  List<Color> get _ladderColors {
    if (_adventure != null) return _adventure!.ladder;
    switch (_theme) {
      case 'royal':
        return const [Color(0xFF7C3AA8), Color(0xFFFFC928), Color(0xFFFFF3A6)];
      case 'neon':
        return const [Color(0xFF123B73), Color(0xFF19E6FF), Color(0xFFFF55E8)];
      case 'classic':
        return const [Color(0xFF5A2D12), Color(0xFFA85D22), Color(0xFFE8AC58)];
      case 'jungle':
        return const [Color(0xFF31542A), Color(0xFFD6AE54), Color(0xFF79A83F)];
      case 'carnival':
      default:
        return const [Color(0xFF8B4A08), Color(0xFFFFB51C), Color(0xFFFFF0A1)];
    }
  }

  Color _numberColor(bool colored) {
    if (colored) return Colors.white;
    if (_adventure != null) return _adventure!.ink;
    switch (_theme) {
      case 'royal':
        return const Color(0xFF4B176E);
      case 'neon':
        return const Color(0xFFD9FAFF);
      case 'classic':
        return const Color(0xFF5D3517);
      case 'jungle':
        return const Color(0xFF29482C);
      case 'carnival':
      default:
        return const Color(0xFF684811);
    }
  }

  Color _themedCellColor(Color color) {
    if (_adventure != null)
      return Color.lerp(color, _adventure!.nests.last, .28)!;
    switch (_theme) {
      case 'royal':
        return Color.lerp(color, const Color(0xFFD886FF), 0.10)!;
      case 'neon':
        return Color.lerp(color, const Color(0xFF39F6FF), 0.12)!;
      case 'classic':
        return Color.lerp(color, Colors.white, 0.04)!;
      case 'jungle':
        return Color.lerp(color, const Color(0xFF45C779), 0.08)!;
      case 'carnival':
      default:
        return color;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (piecesLayer) hits.clear();
    final titleHeight =
        showTitle ? (size.height * 0.135).clamp(40.0, 78.0).toDouble() : 0.0;
    final gap =
        showTitle ? (size.height * 0.012).clamp(4.0, 8.0).toDouble() : 0.0;
    final maxBoardSide = size.height - titleHeight - gap;
    final boardSide = math.min(size.width * _boardWidthFraction, maxBoardSide);
    if (boardSide <= 0) return;
    final totalHeight = titleHeight + gap + boardSide;
    final top = math.max(0.0, (size.height - totalHeight) / 2);
    final boardRect = Rect.fromLTWH(
      (size.width - boardSide) / 2,
      top + titleHeight + gap,
      boardSide,
      boardSide,
    );
    final titleRect = Rect.fromCenter(
      center: Offset(size.width / 2, top + titleHeight / 2),
      width: math.min(size.width * 0.92, boardSide * 0.96),
      height: titleHeight,
    );
    final hasFrame = frameImage != null ||
        (boardArtwork != null && _snakeFrameAssets.containsKey(_theme));
    final frameInset =
        hasFrame ? (_theme == 'jungle' ? 0.132 : 0.086) : 0.025;
    final playRect = boardRect.deflate(boardSide * frameInset);
    final cell = playRect.width / 10;

    if (piecesLayer) {
      if (artworkReady && showPieces) _drawPieces(canvas, playRect, cell);
    } else {
      if (showTitle) _drawTitle(canvas, titleRect);
      if (!artworkReady) return;

      final image = boardArtwork;
      if (image != null) {
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          Rect.fromCenter(
            center: boardRect.center,
            width: boardSide * _artworkWidthToBoard,
            height: boardSide * _artworkHeightToBoard,
          ),
          Paint()..filterQuality = FilterQuality.low,
        );
        return;
      }

      _drawShell(canvas, boardRect);
      if (_adventure != null) {
        canvas.save();
        canvas.clipRRect(RRect.fromRectXY(boardRect, 24, 24));
        _adventure!.paintTexture(canvas, boardRect);
        canvas.restore();
      }

      canvas.save();
      canvas.clipRRect(RRect.fromRectXY(playRect, cell * 0.12, cell * 0.12));
      _drawTiles(canvas, playRect, cell);
      _drawLadders(canvas, playRect, cell);
      _drawSnakes(canvas, playRect, cell);
      _drawNumbers(canvas, playRect, cell);
      canvas.restore();
    }
  }

  void _drawTitle(Canvas canvas, Rect rect) {
    final image = titlePlaque;
    if (image != null && _theme == 'carnival') {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        rect,
        Paint()
          ..isAntiAlias = true
          ..filterQuality = FilterQuality.high,
      );
    } else {
      final p = Paint()..isAntiAlias = true;
      if (_theme == 'neon') {
        p
          ..color = const Color(0xAA23E7FF)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
        canvas.drawRRect(RRect.fromRectXY(rect.deflate(2), 18, 18), p);
        p.maskFilter = null;
      }
      p.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: _titleColors,
      ).createShader(rect);
      canvas.drawRRect(RRect.fromRectXY(rect, 18, 18), p);
      p.shader = null;
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(2.0, rect.height * 0.055)
        ..color = _theme == 'neon'
            ? const Color(0xFF38F4FF)
            : const Color(0xFFFFD426);
      canvas.drawRRect(RRect.fromRectXY(rect.deflate(2), 16, 16), p);
      p
        ..strokeWidth = math.max(1.0, rect.height * 0.025)
        ..color = _theme == 'jungle'
            ? const Color(0xFF8FE36B)
            : Colors.white.withAlpha(125);
      canvas.drawRRect(RRect.fromRectXY(rect.deflate(7), 12, 12), p);
      p.style = PaintingStyle.fill;
    }
    _drawOutlinedText(
      canvas,
      'Snakes & Ladders',
      rect.center.translate(0, -rect.height * 0.07),
      rect.height * 0.36,
      _theme == 'neon' ? const Color(0xFFE6FFFF) : const Color(0xFFFFF34D),
      _theme == 'neon' ? const Color(0xFF701E9B) : const Color(0xFF632000),
    );
    _drawText(
      canvas,
      _themeLabel,
      rect.center.translate(0, rect.height * 0.28),
      _theme == 'neon' ? const Color(0xFF5AFAFF) : Colors.white,
      rect.height * 0.13,
      weight: FontWeight.w900,
    );
  }

  void _drawShell(Canvas canvas, Rect rect) {
    final p = Paint()..isAntiAlias = true;
    final shadow = Rect.fromCenter(
      center: rect.center.translate(0, rect.height * 0.035),
      width: rect.width * 1.02,
      height: rect.height * 1.01,
    );
    p.color = const Color(0x99000000);
    canvas.drawRRect(RRect.fromRectXY(shadow, 28, 28), p);

    final frame = frameImage;
    if (frame != null) {
      canvas.save();
      canvas.clipRRect(RRect.fromRectXY(rect, 24, 24));
      canvas.drawImageRect(
        frame,
        Rect.fromLTWH(0, 0, frame.width.toDouble(), frame.height.toDouble()),
        rect,
        Paint()
          ..isAntiAlias = true
          ..filterQuality = FilterQuality.medium,
      );
      canvas.restore();
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = rect.width * 0.006
        ..color = Color.lerp(_outerGridColor, Colors.white, 0.36)!;
      canvas.drawRRect(RRect.fromRectXY(rect.deflate(2), 22, 22), p);
      p.style = PaintingStyle.fill;
      return;
    }

    p.color = Colors.white;
    p.shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: _shellColors,
    ).createShader(rect);
    canvas.drawRRect(RRect.fromRectXY(rect, 24, 24), p);
    p.shader = null;

    final inner = rect.deflate(rect.width * 0.018);
    p.color = _innerShellColor;
    canvas.drawRRect(RRect.fromRectXY(inner, 18, 18), p);
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = rect.width * 0.006
      ..color = Color.lerp(_outerGridColor, Colors.white, 0.34)!;
    canvas.drawRRect(RRect.fromRectXY(rect.deflate(4), 22, 22), p);
    p.style = PaintingStyle.fill;
  }

  void _drawTiles(Canvas canvas, Rect rect, double cell) {
    final p = Paint()..isAntiAlias = true;
    for (var n = 1; n <= 100; n++) {
      final r = _cellRect(rect, cell, n);
      // Grid strokes are translucent. Reset the paint alpha before filling
      // the next tile, otherwise the frame bleeds through almost every cell.
      p.color = Colors.white;
      final cellColor = _coloredCells[n];
      if (cellColor != null) {
        final themedCellColor = _themedCellColor(cellColor);
        p.shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(themedCellColor, Colors.white, 0.20)!,
            themedCellColor,
            Color.lerp(themedCellColor, Colors.black, 0.12)!,
          ],
        ).createShader(r);
        canvas.drawRect(r, p);
        p.shader = null;
      } else {
        p.shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _plainCellColors(n),
        ).createShader(r);
        canvas.drawRect(r, p);
        p.shader = null;
      }

      _drawTileTexture(canvas, r, cell, n);

      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, cell * 0.025)
        ..color = _gridColor;
      canvas.drawRect(r, p);
      p.style = PaintingStyle.fill;

      if (_starCells.contains(n)) {
        _drawSafeMark(
          canvas,
          r.center,
          cell * 0.30,
          _starOutlineFor(cellColor ?? goldColor),
        );
      }
    }

    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2.0, cell * 0.055)
      ..color = _outerGridColor;
    canvas.drawRect(rect, p);
    p.style = PaintingStyle.fill;
  }

  Color _starOutlineFor(Color color) {
    if (color == boardRed) return const Color(0xFFB91825);
    if (color == boardBlue) return const Color(0xFF126AC6);
    if (color == boardGreen) return const Color(0xFF1D8B39);
    if (color == boardPurple) return const Color(0xFF8B22B7);
    return const Color(0xFFB78000);
  }

  void _drawTileTexture(Canvas canvas, Rect rect, double cell, int number) {
    if (_adventure != null) {
      _adventure!.paintTexture(canvas, rect, opacity: .4);
      return;
    }
    final p = Paint()
      ..isAntiAlias = true
      ..strokeCap = StrokeCap.round;
    switch (_theme) {
      case 'royal':
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.7, cell * 0.018)
          ..color = const Color(0x557B319D);
        final c = rect.bottomRight - Offset(cell * 0.17, cell * 0.17);
        canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy - cell * 0.09)
            ..lineTo(c.dx + cell * 0.07, c.dy)
            ..lineTo(c.dx, c.dy + cell * 0.09)
            ..lineTo(c.dx - cell * 0.07, c.dy)
            ..close(),
          p,
        );
        break;
      case 'neon':
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.8, cell * 0.022)
          ..color = (number.isEven
                  ? const Color(0xFF27E8FF)
                  : const Color(0xFFFF4BDF))
              .withAlpha(72);
        final node = rect.bottomRight - Offset(cell * 0.15, cell * 0.15);
        canvas.drawLine(
          Offset(rect.left + cell * 0.55, node.dy),
          node,
          p,
        );
        canvas.drawLine(
          Offset(node.dx, rect.top + cell * 0.55),
          node,
          p,
        );
        p.style = PaintingStyle.fill;
        canvas.drawCircle(node, cell * 0.035, p);
        break;
      case 'classic':
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.7, cell * 0.016)
          ..color = const Color(0x40734A1E);
        final y = rect.bottom - cell * (number.isEven ? 0.19 : 0.25);
        canvas.drawLine(
          Offset(rect.left + cell * 0.45, y),
          Offset(rect.right - cell * 0.10, y - cell * 0.04),
          p,
        );
        break;
      case 'jungle':
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.8, cell * 0.022)
          ..color = const Color(0x553A622F);
        final start = rect.bottomRight - Offset(cell * 0.10, cell * 0.12);
        canvas.drawLine(start, start - Offset(cell * 0.16, cell * 0.10), p);
        canvas.drawLine(
          start - Offset(cell * 0.16, cell * 0.10),
          start - Offset(cell * 0.11, cell * 0.23),
          p,
        );
        break;
      case 'carnival':
      default:
        if (number % 4 == 0) {
          p
            ..style = PaintingStyle.fill
            ..color = (number.isEven ? boardRed : boardBlue).withAlpha(72);
          canvas.drawCircle(
            rect.bottomRight - Offset(cell * 0.15, cell * 0.15),
            cell * 0.035,
            p,
          );
        }
    }
  }

  void _drawSafeMark(
    Canvas canvas,
    Offset center,
    double radius,
    Color outline,
  ) {
    switch (_theme) {
      case 'royal':
        _drawCrownMark(canvas, center, radius, outline);
        break;
      case 'neon':
        _drawDiamondMark(canvas, center, radius, outline);
        break;
      case 'classic':
        _drawShieldMark(canvas, center, radius, outline);
        break;
      case 'jungle':
        _drawLeafMark(canvas, center, radius, outline);
        break;
      case 'carnival':
      default:
        _drawStar(canvas, center, radius, Colors.white, outline);
    }
  }

  void _drawCrownMark(
      Canvas canvas, Offset center, double radius, Color outline) {
    final path = Path()
      ..moveTo(center.dx - radius, center.dy + radius * 0.46)
      ..lineTo(center.dx - radius * 0.82, center.dy - radius * 0.52)
      ..lineTo(center.dx - radius * 0.30, center.dy - radius * 0.04)
      ..lineTo(center.dx, center.dy - radius * 0.78)
      ..lineTo(center.dx + radius * 0.30, center.dy - radius * 0.04)
      ..lineTo(center.dx + radius * 0.82, center.dy - radius * 0.52)
      ..lineTo(center.dx + radius, center.dy + radius * 0.46)
      ..close();
    final p = Paint()
      ..isAntiAlias = true
      ..color = Colors.white;
    canvas.drawPath(path, p);
    p
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = math.max(1.0, radius * 0.16)
      ..color = outline;
    canvas.drawPath(path, p);
  }

  void _drawDiamondMark(
      Canvas canvas, Offset center, double radius, Color outline) {
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..lineTo(center.dx + radius * 0.86, center.dy)
      ..lineTo(center.dx, center.dy + radius)
      ..lineTo(center.dx - radius * 0.86, center.dy)
      ..close();
    final glow = Paint()
      ..isAntiAlias = true
      ..color = const Color(0xFF4AFAFF).withAlpha(190)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.36);
    canvas.drawPath(path, glow);
    final p = Paint()
      ..isAntiAlias = true
      ..color = Colors.white;
    canvas.drawPath(path, p);
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, radius * 0.15)
      ..color = outline;
    canvas.drawPath(path, p);
  }

  void _drawShieldMark(
      Canvas canvas, Offset center, double radius, Color outline) {
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..quadraticBezierTo(center.dx + radius, center.dy - radius * 0.72,
          center.dx + radius * 0.78, center.dy + radius * 0.20)
      ..quadraticBezierTo(center.dx + radius * 0.50, center.dy + radius * 0.72,
          center.dx, center.dy + radius)
      ..quadraticBezierTo(center.dx - radius * 0.50, center.dy + radius * 0.72,
          center.dx - radius * 0.78, center.dy + radius * 0.20)
      ..quadraticBezierTo(center.dx - radius, center.dy - radius * 0.72,
          center.dx, center.dy - radius)
      ..close();
    final p = Paint()
      ..isAntiAlias = true
      ..color = Colors.white;
    canvas.drawPath(path, p);
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, radius * 0.15)
      ..color = outline;
    canvas.drawPath(path, p);
  }

  void _drawLeafMark(
      Canvas canvas, Offset center, double radius, Color outline) {
    final path = Path()
      ..moveTo(center.dx - radius * 0.88, center.dy + radius * 0.55)
      ..cubicTo(
        center.dx - radius * 0.65,
        center.dy - radius * 0.85,
        center.dx + radius * 0.62,
        center.dy - radius,
        center.dx + radius * 0.82,
        center.dy - radius * 0.55,
      )
      ..cubicTo(
        center.dx + radius * 0.55,
        center.dy + radius * 0.70,
        center.dx - radius * 0.55,
        center.dy + radius,
        center.dx - radius * 0.88,
        center.dy + radius * 0.55,
      )
      ..close();
    final p = Paint()
      ..isAntiAlias = true
      ..color = Colors.white;
    canvas.drawPath(path, p);
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, radius * 0.14)
      ..color = outline;
    canvas.drawPath(path, p);
    canvas.drawLine(
      center - Offset(radius * 0.55, -radius * 0.48),
      center + Offset(radius * 0.55, -radius * 0.48),
      p,
    );
  }

  void _drawLadders(Canvas canvas, Rect rect, double cell) {
    for (final entry in ladders.entries) {
      _drawLadder(
        canvas,
        _cellCenter(rect, cell, entry.key),
        _cellCenter(rect, cell, entry.value),
        cell,
      );
    }
  }

  void _drawLadder(Canvas canvas, Offset from, Offset to, double cell) {
    final p = Paint()
      ..isAntiAlias = true
      ..strokeCap = StrokeCap.round;
    final colors = _ladderColors;
    final dir = to - from;
    final len = dir.distance;
    if (len <= 0) return;
    final unit = dir / len;
    final normal = Offset(-unit.dy, unit.dx) * cell * 0.15;
    final start = from + unit * cell * 0.13;
    final end = to - unit * cell * 0.13;
    final a1 = start + normal;
    final a2 = end + normal;
    final b1 = start - normal;
    final b2 = end - normal;

    if (_theme == 'neon') {
      p
        ..strokeWidth = cell * 0.22
        ..color = colors[1].withAlpha(145)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.16);
      canvas.drawLine(a1, a2, p);
      canvas.drawLine(b1, b2, p);
      p.maskFilter = null;
    }

    p
      ..strokeWidth = cell * 0.14
      ..color = colors[0].withAlpha(170);
    canvas.drawLine(a1.translate(2, 3), a2.translate(2, 3), p);
    canvas.drawLine(b1.translate(2, 3), b2.translate(2, 3), p);

    p
      ..strokeWidth = cell * 0.105
      ..color = colors[1];
    canvas.drawLine(a1, a2, p);
    canvas.drawLine(b1, b2, p);
    p
      ..strokeWidth = cell * 0.045
      ..color = colors[2];
    canvas.drawLine(a1, a2, p);
    canvas.drawLine(b1, b2, p);

    final rungCount = math.max(4, (len / (cell * 0.42)).round());
    for (var i = 1; i < rungCount; i++) {
      final t = i / rungCount;
      final c = Offset.lerp(start, end, t)!;
      p
        ..strokeWidth = cell * 0.075
        ..color = colors[1];
      canvas.drawLine(c - normal * 1.05, c + normal * 1.05, p);
      p
        ..strokeWidth = cell * 0.026
        ..color = colors[2];
      canvas.drawLine(c - normal * 0.84, c + normal * 0.84, p);

      if (_theme == 'jungle') {
        p
          ..style = PaintingStyle.fill
          ..color = const Color(0xFF426B2E);
        canvas.drawCircle(c - normal, cell * 0.045, p);
        canvas.drawCircle(c + normal, cell * 0.045, p);
      } else if (_theme == 'neon') {
        p
          ..style = PaintingStyle.fill
          ..color = colors[2];
        canvas.drawCircle(c - normal, cell * 0.028, p);
        canvas.drawCircle(c + normal, cell * 0.028, p);
      } else if (_theme == 'royal' && i.isEven) {
        p
          ..style = PaintingStyle.fill
          ..color = const Color(0xFF8B42D1);
        canvas.drawCircle(c, cell * 0.045, p);
      }
      p.style = PaintingStyle.stroke;
    }

    p.style = PaintingStyle.fill;
    if (_theme == 'royal') {
      p.color = const Color(0xFFFFE06A);
      for (final point in [a1, a2, b1, b2]) {
        canvas.drawCircle(point, cell * 0.085, p);
        p.color = const Color(0xFF8F3CCC);
        canvas.drawCircle(point, cell * 0.038, p);
        p.color = const Color(0xFFFFE06A);
      }
    } else if (_theme == 'jungle') {
      p.color = const Color(0xFF4E9B43).withAlpha(220);
      _drawRotatedOval(
        canvas,
        start - normal * 1.25,
        math.atan2(unit.dy, unit.dx) + 0.7,
        Size(cell * 0.30, cell * 0.14),
        p,
      );
      _drawRotatedOval(
        canvas,
        end + normal * 1.25,
        math.atan2(unit.dy, unit.dx) - 0.7,
        Size(cell * 0.30, cell * 0.14),
        p,
      );
    } else if (_theme == 'carnival') {
      p.color = const Color(0xFFFFF3A6);
      for (final point in [a1, a2, b1, b2]) {
        canvas.drawCircle(point, cell * 0.050, p);
      }
    }
  }

  void _drawSnakes(Canvas canvas, Rect rect, double cell) {
    final colors = _snakePalette;
    var i = 0;
    for (final entry in snakes.entries) {
      _drawSnake(
        canvas,
        _cellCenter(rect, cell, entry.key),
        _cellCenter(rect, cell, entry.value),
        cell,
        colors[i % colors.length],
        i,
      );
      i++;
    }
  }

  (Offset, Offset) _snakeCurve(
      Offset head, Offset tail, double cell, int variant) {
    final dir = tail - head;
    final len = dir.distance;
    if (len <= 0) return (head, tail);
    final unit = dir / len;
    final normal = Offset(-unit.dy, unit.dx);
    final themeSeed = switch (_theme) {
      'ocean' => 5,
      'astral' => 6,
      'volcano' => 7,
      'royal' => 1,
      'neon' => 2,
      'classic' => 3,
      'jungle' => 4,
      _ => 0,
    };
    final direction = (variant + themeSeed).isEven ? 1.0 : -1.0;
    final waveScale = switch (_theme) {
      'ocean' => .32,
      'astral' => .18,
      'volcano' => .25,
      'royal' => 0.96,
      'neon' => 0.50,
      'classic' => 0.62,
      'jungle' => 1.12,
      _ => 0.78,
    };
    final firstTurn = switch (_theme) {
      'neon' => 0.20,
      'classic' => 0.34,
      'jungle' => 0.24,
      _ => 0.29,
    };
    final secondTurn = switch (_theme) {
      'royal' => 0.74,
      'neon' => 0.80,
      'classic' => 0.64,
      'jungle' => 0.70,
      _ => 0.68,
    };
    final wave = normal * cell * waveScale * direction;
    final c1 = head + dir * firstTurn + wave;
    final c2 = head + dir * secondTurn - wave * (_theme == 'jungle' ? 0.72 : 1);
    return (c1, c2);
  }

  void _drawSnake(
    Canvas canvas,
    Offset head,
    Offset tail,
    double cell,
    Color color,
    int variant,
  ) {
    final curve = _snakeCurve(head, tail, cell, variant);
    final c1 = curve.$1;
    final c2 = curve.$2;
    final path = Path()
      ..moveTo(head.dx, head.dy)
      ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, tail.dx, tail.dy);

    if (_theme == 'neon') {
      final glowPaint = Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = cell * 0.62
        ..color = color.withAlpha(180)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.24);
      canvas.drawPath(path, glowPaint);
    }

    final samples = <_SnakeSample>[];
    const sampleCount = 34;
    final baseRadius = switch (_theme) {
      'neon' => 0.085,
      'classic' => 0.10,
      'royal' => 0.12,
      'jungle' => 0.12,
      _ => 0.115,
    };
    final taperRadius = switch (_theme) {
      'neon' => 0.14,
      'classic' => 0.145,
      'royal' => 0.17,
      'jungle' => 0.18,
      _ => 0.165,
    };
    for (var i = 0; i <= sampleCount; i++) {
      final t = i / sampleCount;
      final point = _cubicPoint(head, c1, c2, tail, t);
      final tangent = _cubicTangent(head, c1, c2, tail, t);
      final side = Offset(-tangent.dy, tangent.dx);
      final taper = math.pow(1 - t, 0.72).toDouble();
      final pulseWidth = math.sin(t * math.pi) * 0.035;
      samples.add(_SnakeSample(
        point: point,
        tangent: tangent,
        normal: side,
        radius: cell * (baseRadius + taper * taperRadius + pulseWidth),
      ));
    }

    final shadowPaint = Paint()
      ..isAntiAlias = true
      ..color = const Color(0x60000000);
    for (var i = samples.length - 1; i >= 0; i--) {
      final s = samples[i];
      canvas.drawCircle(
        s.point.translate(cell * 0.055, cell * 0.075),
        s.radius * 1.17,
        shadowPaint,
      );
    }

    final outlinePaint = Paint()
      ..isAntiAlias = true
      ..color = Color.lerp(color, Colors.black, 0.48)!;
    for (var i = samples.length - 1; i >= 0; i--) {
      final s = samples[i];
      canvas.drawCircle(s.point, s.radius * 1.08, outlinePaint);
    }

    final fillPaint = Paint()..isAntiAlias = true;
    for (var i = samples.length - 1; i >= 0; i--) {
      final s = samples[i];
      final highlightCenter = s.point - s.normal * s.radius * 0.32;
      fillPaint.shader = RadialGradient(
        center: const Alignment(-0.38, -0.42),
        colors: [
          Color.lerp(color, Colors.white, 0.62)!,
          color,
          Color.lerp(color, Colors.black, 0.36)!,
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(
        center: highlightCenter,
        radius: s.radius * 1.75,
      ));
      canvas.drawCircle(s.point, s.radius, fillPaint);
      fillPaint.shader = null;
    }

    final linePaint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    linePaint
      ..strokeWidth = cell * 0.065
      ..color = Colors.white.withAlpha(76);
    canvas.drawPath(path, linePaint);
    linePaint
      ..strokeWidth = cell * 0.026
      ..color = Color.lerp(color, Colors.black, 0.28)!.withAlpha(115);
    canvas.drawPath(path.shift(Offset(cell * 0.018, cell * 0.025)), linePaint);

    _drawSnakePattern(canvas, samples, cell, color, variant);

    final detailPaint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill;

    final tailSample = samples.last;
    final tailPath = Path()
      ..moveTo(
        tailSample.point.dx - tailSample.normal.dx * tailSample.radius * 0.58,
        tailSample.point.dy - tailSample.normal.dy * tailSample.radius * 0.58,
      )
      ..lineTo(
        tailSample.point.dx + tailSample.tangent.dx * cell * 0.24,
        tailSample.point.dy + tailSample.tangent.dy * cell * 0.24,
      )
      ..lineTo(
        tailSample.point.dx + tailSample.normal.dx * tailSample.radius * 0.58,
        tailSample.point.dy + tailSample.normal.dy * tailSample.radius * 0.58,
      )
      ..close();
    detailPaint.color = Color.lerp(color, Colors.black, 0.26)!;
    canvas.drawPath(tailPath, detailPaint);

    _drawSnakeHead(
        canvas, head, _cubicTangent(head, c1, c2, tail, 0.035), cell, color);
  }

  void _drawSnakePattern(
    Canvas canvas,
    List<_SnakeSample> samples,
    double cell,
    Color color,
    int variant,
  ) {
    final p = Paint()
      ..isAntiAlias = true
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (_adventure != null) {
      final p = Paint()
        ..isAntiAlias = true
        ..color = _adventure!.accent.withAlpha(210)
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * .028;
      for (var i = 4; i < samples.length - 4; i += 7) {
        final sample = samples[i];
        if (_theme == 'ocean') {
          canvas.drawCircle(sample.point, sample.radius * .45, p);
        } else if (_theme == 'astral') {
          final r = sample.radius * .55;
          canvas.drawLine(
              sample.point - Offset(r, 0), sample.point + Offset(r, 0), p);
          canvas.drawLine(
              sample.point - Offset(0, r), sample.point + Offset(0, r), p);
        } else {
          final side = sample.normal * sample.radius * .8;
          final tangent =
              Offset(-sample.normal.dy, sample.normal.dx) * sample.radius * .5;
          canvas.drawPath(
              Path()
                ..moveTo(sample.point.dx - side.dx, sample.point.dy - side.dy)
                ..lineTo(
                    sample.point.dx + tangent.dx, sample.point.dy + tangent.dy)
                ..lineTo(sample.point.dx + side.dx, sample.point.dy + side.dy),
              p);
        }
      }
      return;
    }
    switch (_theme) {
      case 'royal':
        p
          ..style = PaintingStyle.fill
          ..color = const Color(0xFFFFE06A).withAlpha(205);
        for (var i = 4; i < samples.length - 4; i += 3) {
          final s = samples[i];
          final scale = s.radius * 0.46;
          final path = Path()
            ..moveTo(s.point.dx - s.tangent.dx * scale,
                s.point.dy - s.tangent.dy * scale)
            ..lineTo(s.point.dx + s.normal.dx * scale,
                s.point.dy + s.normal.dy * scale)
            ..lineTo(s.point.dx + s.tangent.dx * scale,
                s.point.dy + s.tangent.dy * scale)
            ..lineTo(s.point.dx - s.normal.dx * scale,
                s.point.dy - s.normal.dy * scale)
            ..close();
          canvas.drawPath(path, p);
          p
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(0.8, cell * 0.018)
            ..color = const Color(0xFF71329B).withAlpha(180);
          canvas.drawPath(path, p);
          p
            ..style = PaintingStyle.fill
            ..color = const Color(0xFFFFE06A).withAlpha(205);
        }
        break;
      case 'neon':
        for (var i = 3; i < samples.length - 3; i += 3) {
          final s = samples[i];
          final accent = (i + variant).isEven
              ? const Color(0xFF5AFAFF)
              : const Color(0xFFFF57E8);
          p
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.2, cell * 0.050)
            ..color = accent
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.045);
          canvas.drawLine(
            s.point - s.normal * s.radius * 0.68,
            s.point + s.normal * s.radius * 0.68,
            p,
          );
          p.maskFilter = null;
          p
            ..style = PaintingStyle.fill
            ..color = Colors.white;
          canvas.drawCircle(
            s.point + s.normal * (i.isEven ? 1 : -1) * s.radius * 0.43,
            s.radius * 0.13,
            p,
          );
        }
        break;
      case 'classic':
        for (var i = 4; i < samples.length - 3; i += 4) {
          final s = samples[i];
          p
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.0, cell * 0.035)
            ..color = Color.lerp(color, Colors.black, 0.48)!.withAlpha(165);
          canvas.drawLine(
            s.point - s.normal * s.radius * 0.68,
            s.point + s.normal * s.radius * 0.68,
            p,
          );
        }
        p
          ..style = PaintingStyle.fill
          ..color = const Color(0xFFFFF1B8).withAlpha(205);
        for (var i = 7; i < samples.length - 5; i += 7) {
          final s = samples[i];
          canvas.drawCircle(s.point, s.radius * 0.19, p);
        }
        break;
      case 'jungle':
        for (var i = 4; i < samples.length - 4; i += 4) {
          final s = samples[i];
          p
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.0, cell * 0.030)
            ..color = const Color(0xFF173D25).withAlpha(145);
          final tip = s.point + s.tangent * s.radius * 0.18;
          canvas.drawLine(s.point - s.normal * s.radius * 0.62, tip, p);
          canvas.drawLine(s.point + s.normal * s.radius * 0.62, tip, p);
        }
        p
          ..style = PaintingStyle.fill
          ..color = const Color(0xFF8BD65F).withAlpha(225);
        for (var i = 8; i < samples.length - 7; i += 8) {
          final s = samples[i];
          final side = i.isEven ? 1.0 : -1.0;
          _drawRotatedOval(
            canvas,
            s.point + s.normal * side * s.radius * 0.95,
            math.atan2(s.tangent.dy, s.tangent.dx) + side * 0.72,
            Size(s.radius * 0.72, s.radius * 0.34),
            p,
          );
        }
        break;
      case 'carnival':
      default:
        for (var i = 4; i < samples.length - 3; i += 4) {
          final s = samples[i];
          p
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.0, cell * 0.030)
            ..color = Color.lerp(color, Colors.black, 0.30)!.withAlpha(95);
          canvas.drawLine(
            s.point - s.normal * s.radius * 0.58,
            s.point + s.normal * s.radius * 0.58,
            p,
          );
        }
        p.style = PaintingStyle.fill;
        for (var i = 5; i < samples.length - 6; i += 5) {
          final s = samples[i];
          final side = i.isEven ? 1.0 : -1.0;
          p.color = Color.lerp(color, Colors.white, 0.50)!.withAlpha(210);
          canvas.drawCircle(
            s.point + s.normal * side * s.radius * 0.45,
            s.radius * 0.20,
            p,
          );
        }
    }
  }

  void _drawSnakeHead(
    Canvas canvas,
    Offset head,
    Offset tangent,
    double cell,
    Color color,
  ) {
    final face = -tangent;
    final side = Offset(-face.dy, face.dx);
    final angle = math.atan2(face.dy, face.dx);
    final headCenter = head + face * cell * 0.045;
    final headPaint = Paint()..isAntiAlias = true;
    final headRadius = cell * 0.35;

    headPaint.color = const Color(0x66000000);
    _drawRotatedOval(
      canvas,
      headCenter.translate(cell * 0.035, cell * 0.055),
      angle,
      Size(headRadius * 1.85, headRadius * 1.25),
      headPaint,
    );

    headPaint.shader = RadialGradient(
      center: const Alignment(-0.32, -0.42),
      colors: [
        Color.lerp(color, Colors.white, 0.70)!,
        color,
        Color.lerp(color, Colors.black, 0.42)!,
      ],
      stops: const [0.0, 0.55, 1.0],
    ).createShader(
        Rect.fromCircle(center: headCenter, radius: headRadius * 1.3));
    _drawRotatedOval(
      canvas,
      headCenter,
      angle,
      Size(headRadius * 1.85, headRadius * 1.28),
      headPaint,
    );
    headPaint.shader = null;
    headPaint
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, cell * 0.035)
      ..color = Color.lerp(color, Colors.black, 0.50)!;
    _drawRotatedOval(
      canvas,
      headCenter,
      angle,
      Size(headRadius * 1.85, headRadius * 1.28),
      headPaint,
    );
    headPaint.style = PaintingStyle.fill;

    headPaint.color = Color.lerp(color, Colors.white, 0.45)!.withAlpha(135);
    _drawRotatedOval(
      canvas,
      headCenter - side * cell * 0.10 - face * cell * 0.03,
      angle,
      Size(headRadius * 0.48, headRadius * 0.22),
      headPaint,
    );

    final eyeA = headCenter + face * cell * 0.16 + side * cell * 0.115;
    final eyeB = headCenter + face * cell * 0.16 - side * cell * 0.115;
    headPaint.color = Colors.white;
    canvas.drawCircle(eyeA, cell * 0.070, headPaint);
    canvas.drawCircle(eyeB, cell * 0.070, headPaint);
    headPaint.color = const Color(0xFF130B17);
    canvas.drawCircle(eyeA + face * cell * 0.018, cell * 0.032, headPaint);
    canvas.drawCircle(eyeB + face * cell * 0.018, cell * 0.032, headPaint);
    headPaint.color = Colors.white.withAlpha(190);
    canvas.drawCircle(eyeA + face * cell * 0.030 - side * cell * 0.018,
        cell * 0.012, headPaint);
    canvas.drawCircle(eyeB + face * cell * 0.030 + side * cell * 0.018,
        cell * 0.012, headPaint);

    headPaint
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, cell * 0.018)
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF5D171D).withAlpha(170);
    canvas.drawArc(
      Rect.fromCenter(
        center: headCenter + face * cell * 0.22,
        width: cell * 0.20,
        height: cell * 0.12,
      ),
      angle + 0.22,
      math.pi - 0.44,
      false,
      headPaint,
    );

    headPaint
      ..strokeWidth = math.max(1.0, cell * 0.024)
      ..color = const Color(0xFFE01648);
    final tongueStart = headCenter + face * cell * 0.34;
    final tongueEnd = headCenter + face * cell * 0.55;
    canvas.drawLine(tongueStart, tongueEnd, headPaint);
    canvas.drawLine(tongueEnd, tongueEnd + side * cell * 0.075, headPaint);
    canvas.drawLine(tongueEnd, tongueEnd - side * cell * 0.075, headPaint);
    headPaint.style = PaintingStyle.fill;
    _drawHeadThemeDetail(
      canvas,
      headCenter,
      face,
      side,
      eyeA,
      eyeB,
      cell,
      color,
    );
  }

  void _drawHeadThemeDetail(
    Canvas canvas,
    Offset center,
    Offset face,
    Offset side,
    Offset eyeA,
    Offset eyeB,
    double cell,
    Color color,
  ) {
    final p = Paint()
      ..isAntiAlias = true
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (_theme) {
      case 'royal':
        final base = center - face * cell * 0.22;
        final path = Path()
          ..moveTo(
              (base - side * cell * 0.24).dx, (base - side * cell * 0.24).dy)
          ..lineTo((base - side * cell * 0.18 - face * cell * 0.22).dx,
              (base - side * cell * 0.18 - face * cell * 0.22).dy)
          ..lineTo(
              (base - face * cell * 0.10).dx, (base - face * cell * 0.10).dy)
          ..lineTo((base + side * cell * 0.18 - face * cell * 0.22).dx,
              (base + side * cell * 0.18 - face * cell * 0.22).dy)
          ..lineTo(
              (base + side * cell * 0.24).dx, (base + side * cell * 0.24).dy)
          ..close();
        p.color = const Color(0xFFFFD426);
        canvas.drawPath(path, p);
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.0, cell * 0.025)
          ..color = const Color(0xFF7D3A13);
        canvas.drawPath(path, p);
        p
          ..style = PaintingStyle.fill
          ..color = const Color(0xFF9D3BE0);
        canvas.drawCircle(base - face * cell * 0.08, cell * 0.035, p);
        break;
      case 'neon':
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.2, cell * 0.045)
          ..color = const Color(0xFF4AFAFF)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.025);
        canvas.drawLine(
            eyeA - side * cell * 0.04, eyeB + side * cell * 0.04, p);
        p.maskFilter = null;
        p
          ..style = PaintingStyle.fill
          ..color = const Color(0xFFFF55E8);
        canvas.drawCircle(center - face * cell * 0.22, cell * 0.040, p);
        break;
      case 'classic':
        p.color = const Color(0xFF5A2518).withAlpha(190);
        canvas.drawCircle(
            center + face * cell * 0.25 - side * cell * 0.065, cell * 0.018, p);
        canvas.drawCircle(
            center + face * cell * 0.25 + side * cell * 0.065, cell * 0.018, p);
        break;
      case 'jungle':
        p.color = const Color(0xFF8AD45D).withAlpha(230);
        _drawRotatedOval(
          canvas,
          center - face * cell * 0.20 + side * cell * 0.22,
          math.atan2(face.dy, face.dx) + 0.9,
          Size(cell * 0.27, cell * 0.12),
          p,
        );
        _drawRotatedOval(
          canvas,
          center - face * cell * 0.20 - side * cell * 0.22,
          math.atan2(face.dy, face.dx) - 0.9,
          Size(cell * 0.27, cell * 0.12),
          p,
        );
        break;
      case 'carnival':
      default:
        p.color = Color.lerp(color, Colors.white, 0.68)!.withAlpha(210);
        canvas.drawCircle(
            center + face * cell * 0.20 + side * cell * 0.22, cell * 0.035, p);
        canvas.drawCircle(
            center + face * cell * 0.20 - side * cell * 0.22, cell * 0.035, p);
    }
  }

  void _drawRotatedOval(
    Canvas canvas,
    Offset center,
    double angle,
    Size size,
    Paint paint,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset.zero, width: size.width, height: size.height),
      paint,
    );
    canvas.restore();
  }

  Offset _cubicPoint(Offset a, Offset b, Offset c, Offset d, double t) {
    final mt = 1 - t;
    return a * (mt * mt * mt) +
        b * (3 * mt * mt * t) +
        c * (3 * mt * t * t) +
        d * (t * t * t);
  }

  Offset _cubicTangent(Offset a, Offset b, Offset c, Offset d, double t) {
    final mt = 1 - t;
    final tangent = (b - a) * (3 * mt * mt) +
        (c - b) * (6 * mt * t) +
        (d - c) * (3 * t * t);
    final distance = tangent.distance;
    if (distance == 0) return const Offset(1, 0);
    return tangent / distance;
  }

  void _drawNumbers(Canvas canvas, Rect rect, double cell) {
    for (var n = 1; n <= 100; n++) {
      final r = _cellRect(rect, cell, n);
      final colored = _coloredCells.containsKey(n);
      _drawText(
        canvas,
        n.toString(),
        r.topLeft + Offset(cell * 0.16, cell * 0.14),
        _numberColor(colored),
        n == 100 ? cell * 0.29 : cell * 0.25,
        weight: FontWeight.w900,
        align: TextAlign.left,
        anchorMode: _TextAnchor.topLeft,
      );
    }
  }

  void _drawPieces(Canvas canvas, Rect rect, double cell) {
    final snap = snapshot;
    final pieces = snap?.pieces ?? const <PieceState>[];
    final legal = snap?.availableMoves.toSet() ?? const <String>{};
    if (pieces.isEmpty) {
      final previewCells = [69, 42, 6, 23];
      for (var i = 0; i < previewCells.length; i++) {
        _drawToken(
          canvas,
          _cellCenter(rect, cell, previewCells[i]),
          cell * 0.34,
          _seatColor(i),
          false,
          false,
          seat: i,
        );
      }
      return;
    }

    final groups = <int, List<PieceState>>{};
    for (final piece in pieces) {
      groups.putIfAbsent(piece.progress.clamp(1, 100), () => []).add(piece);
    }

    final draws = <_PieceDraw>[];
    for (final entry in groups.entries) {
      final total = entry.value.length;
      var center = _cellCenter(rect, cell, entry.key);
      if (entry.key == 1 && total > 1) {
        center += Offset(cell * 0.14, -cell * 0.14);
      }
      for (var i = 0; i < total; i++) {
        draws.add(_PieceDraw(
          piece: entry.value[i],
          center: center,
          index: i,
          total: total,
        ));
      }
    }

    for (final draw in draws) {
      var pos = _stackedPosition(draw.center, draw.index, draw.total, cell);
      final travel = motion.sample(draw.piece.pieceId);
      if (travel != null) {
        final from = _cellCenter(rect, cell, travel.leg.from.clamp(1, 100));
        final to = _cellCenter(rect, cell, travel.leg.to.clamp(1, 100));
        if (travel.leg.kind == TravelKind.slide) {
          final variant = snakes.keys.toList().indexOf(travel.leg.from);
          final curve = _snakeCurve(from, to, cell, variant < 0 ? 0 : variant);
          pos = _cubicPoint(from, curve.$1, curve.$2, to, travel.fraction);
        } else {
          pos = Offset.lerp(from, to, travel.fraction)! -
              Offset(0, cell * travel.lift);
        }
      }
      final radius = cell *
          (draw.total >= 4
              ? 0.18
              : draw.total == 3
                  ? 0.21
                  : 0.29);
      final isLegal = !motion.isMoving &&
          snap?.status == 'playing' &&
          snap?.currentTurnSeat == mySeat &&
          draw.piece.seat == mySeat &&
          legal.contains(draw.piece.pieceId);
      hits.add(_SnakeHit(draw.piece.pieceId, pos, radius, isLegal));
      _drawToken(
        canvas,
        pos,
        radius,
        _seatColor(draw.piece.seat),
        isLegal,
        snap?.currentTurnSeat == draw.piece.seat,
        seat: draw.piece.seat,
      );
    }
  }

  void _drawToken(
    Canvas canvas,
    Offset c,
    double r,
    Color color,
    bool legal,
    bool active, {
    required int seat,
  }) {
    final p = Paint()..isAntiAlias = true;
    if (legal) {
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * (legal ? 0.30 : 0.18)
        ..color = goldColor.withAlpha(
          legal ? (105 + pulse * 120).round() : (60 + pulse * 70).round(),
        );
      canvas.drawCircle(c, r * (legal ? 1.78 : 1.48), p);
      p.style = PaintingStyle.fill;
    }
    p.color = const Color(0x66000000);
    canvas.drawOval(
      Rect.fromCenter(
        center: c.translate(0, r * 0.72),
        width: r * 1.9,
        height: r * 0.42,
      ),
      p,
    );

    if (seat == mySeat && tokenStyle != TokenStyle.classic) {
      paintToken(canvas, c, r, color, tokenStyle);
      return;
    }
    final image = pieceImages[seat.clamp(0, 3)];
    if (image != null) {
      final imageH = r * 2.62;
      final imageW = imageH * image.width / image.height;
      final dest = Rect.fromCenter(
        center: c.translate(0, -r * 0.18),
        width: imageW,
        height: imageH,
      );
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        dest,
        Paint()
          ..isAntiAlias = true
          ..filterQuality = FilterQuality.high,
      );
      return;
    }

    final lightColor = Color.lerp(color, Colors.white, 0.50)!;
    final darkColor = Color.lerp(color, Colors.black, 0.42)!;
    final baseRect = Rect.fromCenter(
      center: c.translate(0, r * 0.48),
      width: r * 1.58,
      height: r * 0.42,
    );
    p.shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [lightColor, color, darkColor],
    ).createShader(baseRect);
    canvas.drawOval(baseRect, p);
    p.shader = null;
    p.color = darkColor;
    canvas.drawOval(
      Rect.fromCenter(
        center: c.translate(0, r * 0.16),
        width: r * 1.0,
        height: r * 1.28,
      ),
      p,
    );
    p.shader = RadialGradient(
      center: const Alignment(-0.28, -0.38),
      colors: [lightColor, color, darkColor],
    ).createShader(
        Rect.fromCircle(center: c.translate(0, -r * 0.66), radius: r));
    canvas.drawCircle(c.translate(0, -r * 0.56), r * 0.48, p);
    p.shader = null;
    p.color = Colors.white.withAlpha(140);
    canvas.drawOval(
      Rect.fromCenter(
        center: c.translate(-r * 0.18, -r * 0.82),
        width: r * 0.24,
        height: r * 0.15,
      ),
      p,
    );
  }

  Rect _cellRect(Rect inner, double cell, int number) {
    final rowFromBottom = (number - 1) ~/ 10;
    final colInRow = (number - 1) % 10;
    final col = rowFromBottom.isEven ? colInRow : 9 - colInRow;
    final row = 9 - rowFromBottom;
    return Rect.fromLTWH(
      inner.left + col * cell,
      inner.top + row * cell,
      cell,
      cell,
    );
  }

  Offset _cellCenter(Rect inner, double cell, int number) =>
      _cellRect(inner, cell, number).center;

  Offset _stackedPosition(Offset center, int index, int total, double cell) {
    if (total <= 1) return center;
    final d = cell *
        (total >= 4
            ? 0.16
            : total == 3
                ? 0.18
                : 0.20);
    final offsets = switch (total) {
      2 => [Offset(-d, 0), Offset(d, 0)],
      3 => [Offset(0, -d), Offset(-d, d), Offset(d, d)],
      _ => [Offset(-d, -d), Offset(d, -d), Offset(-d, d), Offset(d, d)],
    };
    return center + offsets[index.clamp(0, offsets.length - 1)];
  }

  void _drawStar(
    Canvas canvas,
    Offset center,
    double r,
    Color fill,
    Color outline,
  ) {
    final p = Paint()..isAntiAlias = true;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final rr = i.isEven ? r : r * 0.42;
      final point = center + Offset(math.cos(a), math.sin(a)) * rr;
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    p.color = const Color(0x55000000);
    canvas.drawPath(path.shift(Offset(r * 0.08, r * 0.12)), p);
    p.color = fill;
    canvas.drawPath(path, p);
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, r * 0.12)
      ..color = outline;
    canvas.drawPath(path, p);
    p.style = PaintingStyle.fill;
  }

  Color _seatColor(int seat) =>
      _seatColors[seat.clamp(0, _seatColors.length - 1)];

  void _drawOutlinedText(
    Canvas canvas,
    String text,
    Offset anchor,
    double size,
    Color fill,
    Color outline,
  ) {
    for (final offset in const [
      Offset(-2, -2),
      Offset(2, -2),
      Offset(-2, 2),
      Offset(2, 2),
      Offset(0, 3),
    ]) {
      _drawText(canvas, text, anchor + offset, outline, size,
          weight: FontWeight.w900);
    }
    _drawText(canvas, text, anchor, fill, size, weight: FontWeight.w900);
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset anchor,
    Color color,
    double size, {
    FontWeight weight = FontWeight.w800,
    TextAlign align = TextAlign.center,
    _TextAnchor anchorMode = _TextAnchor.center,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontFamily: 'sans-serif',
          fontWeight: weight,
          height: 1,
          shadows: const [Shadow(color: Colors.black54, blurRadius: 2)],
        ),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
    )..layout();
    final offset = switch (anchorMode) {
      _TextAnchor.center =>
        anchor - Offset(painter.width / 2, painter.height / 2),
      _TextAnchor.topLeft => anchor,
    };
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _SnakesLaddersPainter oldDelegate) {
    if (oldDelegate.piecesLayer != piecesLayer ||
        oldDelegate.artworkReady != artworkReady ||
        oldDelegate.boardArtwork != boardArtwork) {
      return true;
    }
    if (!piecesLayer) {
      return oldDelegate.titlePlaque != titlePlaque ||
          oldDelegate.frameImage != frameImage ||
          oldDelegate.boardTheme != boardTheme ||
          oldDelegate.showTitle != showTitle;
    }
    return oldDelegate.motionRevision != motionRevision ||
        oldDelegate.snapshot != snapshot ||
        oldDelegate.mySeat != mySeat ||
        oldDelegate.tokenStyle != tokenStyle ||
        oldDelegate.pulse != pulse ||
        oldDelegate.frameImage != frameImage ||
        oldDelegate.pieceImages != pieceImages ||
        oldDelegate.boardTheme != boardTheme ||
        oldDelegate.showTitle != showTitle ||
        oldDelegate.showPieces != showPieces;
  }
}

enum _TextAnchor { center, topLeft }
