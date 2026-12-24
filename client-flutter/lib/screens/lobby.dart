part of 'home_screen.dart';

String _art(String id, [String format = 'png']) =>
    'assets/images/rush/rush_${id}_mobile_v1.$format';

const _ink = Color(0xff261444);
const _sun = Color(0xffffdf72);
const _legible = [
  Shadow(color: Color(0xdd110427), blurRadius: 4, offset: Offset(0, 2)),
];

class _TopHud extends StatelessWidget {
  const _TopHud({required this.state, required this.palette});
  final AppState state;
  final _RushPalette palette;
  @override
  Widget build(BuildContext context) {
    final dark = palette.dark;
    final short = MediaQuery.sizeOf(context).height < 650;
    final narrow = MediaQuery.sizeOf(context).width < 370;
    final tint = dark ? Colors.white : _ink;
    final profile = state.isGuest
        ? LudoStringsScope.translate(context, 'Guest')
        : state.displayName;
    void edit() => _showProfileEditor(context, state, palette);
    return Container(
      height: short ? 62 : 72,
      padding: EdgeInsets.symmetric(horizontal: narrow ? 6 : 10),
      decoration: BoxDecoration(
        color: dark ? const Color(0xde160927) : const Color(0xf8fff6f0),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(22)),
        border: Border(
          bottom: BorderSide(color: dark ? Colors.white24 : Colors.black12),
        ),
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: narrow || short ? 44 : 50,
            child: GestureDetector(
              onTap: edit,
              child: Semantics(
                label: 'Edit profile',
                button: true,
                child: _ProfileAvatarPreview(
                  preset: state.avatarPreset,
                  imagePath: state.avatarImagePath,
                ),
              ),
            ),
          ),
          SizedBox(width: narrow ? 5 : 8),
          Expanded(
            child: Semantics(
              button: true,
              label: LudoStringsScope.translate(context, 'Ranked leagues'),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showSeason(context, state, league: true),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(
                      child: Text(
                        profile,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: tint,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 3, bottom: 2),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.shield_rounded,
                              color: dark ? _sun : Colors.deepOrange,
                              size: 15,
                            ),
                            const SizedBox(width: 3),
                            LocalizedText(
                              state.league.title,
                              style: TextStyle(
                                color: dark ? _sun : _ink,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              ' · ${state.rating}',
                              style: TextStyle(
                                color: tint,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (!narrow)
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 14,
                                color: tint,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Semantics(
            button: true,
            label: 'Coin balance',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pushNamed(context, '/shop'),
              child: Container(
                alignment: Alignment.center,
                constraints: BoxConstraints(
                  minHeight: 44,
                  maxWidth: narrow ? 72 : 98,
                ),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(4, 4, 5, 4),
                  decoration: BoxDecoration(
                    color: const Color(0xff28133f),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0x5dffdf72)),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.monetization_on_rounded,
                          size: 24,
                          color: _sun,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '${state.coins}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        if (!narrow) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.add_circle_rounded,
                            size: 20,
                            color: Color(0xff73edb9),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: LudoStringsScope.translate(context, 'How to play'),
            color: tint,
            constraints: const BoxConstraints.tightFor(width: 42, height: 46),
            onPressed: () async {
              await showPlayLesson(context);
              if (context.mounted) state.markGameTutorialSeen();
            },
            icon: const Icon(Icons.school_rounded),
          ),
          PopupMenuButton<int>(
            tooltip: LudoStringsScope.translate(context, 'Settings'),
            icon: Icon(Icons.tune_rounded, color: tint),
            padding: EdgeInsets.zero,
            onSelected: (choice) {
              switch (choice) {
                case 0:
                  edit();
                case 1:
                  state.toggleDarkMode();
                case 2:
                  state.setMusicEnabled(!state.musicEnabled);
                case 3:
                  AppPlatformService.openUrl(AppPlatformService.storeListing);
                case 4:
                  Navigator.pushNamed(context, '/history');
              }
            },
            itemBuilder: (_) => [
              for (final item in [
                (Icons.account_circle_rounded, 'Edit profile'),
                (
                  dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                  dark ? 'Switch to light mode' : 'Switch to dark mode',
                ),
                (
                  state.musicEnabled
                      ? Icons.music_off_rounded
                      : Icons.music_note_rounded,
                  state.musicEnabled ? 'Mute music' : 'Turn on music',
                ),
                (Icons.star_rate_rounded, 'Rate App'),
                (Icons.history_rounded, 'History'),
              ].indexed)
                PopupMenuItem(
                  value: item.$1,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(item.$2.$1, size: 20),
                      const SizedBox(width: 12),
                      Flexible(child: LocalizedText(item.$2.$2)),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LobbyStage extends StatelessWidget {
  const _LobbyStage({
    required this.state,
    required this.palette,
    required this.pulse,
  });
  final AppState state;
  final _RushPalette palette;
  final AnimationController pulse;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Preserve the minimum touch targets first. On very short windows the
      // lobby scrolls as one unit instead of squeezing the labels to fit.
      final h = math.max(312.0, box.maxHeight);
      final compact = h < 410;
      final margin = box.maxWidth < 360 ? 10.0 : 16.0;
      final gap = compact ? 7.0 : 11.0;
      final play = (h * .15).clamp(62.0, 92.0);
      final modes = (h * .175).clamp(72.0, 110.0);
      final extras = (h * .125).clamp(52.0, 78.0);
      final stage = h - play - modes - extras - 3 * gap;
      return SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: SizedBox(
          height: h,
          child: Column(
            children: [
              SizedBox(
                height: stage,
                child: _Showcase(state: state, pulse: pulse),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: margin),
                child: SizedBox(
                  height: play,
                  child: _QuickPlay(state: state),
                ),
              ),
              SizedBox(height: gap),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: margin),
                child: SizedBox(
                  height: modes,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _ClassicTile(
                          label: '2 Player',
                          detail: 'Online',
                          colors: const [Color(0xfffb5777), Color(0xffab143e)],
                          pawns: const ['red', 'blue'],
                          onPlay: () => state.startQuickMatch('classic_2p'),
                        ),
                      ),
                      SizedBox(width: gap),
                      Expanded(
                        child: _ClassicTile(
                          label: '4 Player',
                          detail: 'Online',
                          colors: const [Color(0xff498dff), Color(0xff2143b5)],
                          pawns: const ['red', 'yellow', 'green', 'blue'],
                          onPlay: () => state.startQuickMatch('classic_4p'),
                        ),
                      ),
                      SizedBox(width: gap),
                      Expanded(
                        child: _ClassicTile(
                          label: 'Teams',
                          detail: '2 vs 2',
                          colors: const [Color(0xff13beb7), Color(0xff006967)],
                          pawns: const ['red', 'yellow', 'blue', 'green'],
                          teams: true,
                          onPlay: () =>
                              state.startSpecialMatch(AppState.teamLudoMode),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: gap),
              Container(
                height: extras,
                margin: EdgeInsets.symmetric(horizontal: margin),
                decoration: BoxDecoration(
                  color: palette.dark
                      ? const Color(0xf42a1647)
                      : const Color(0xf8fff4ed),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: palette.dark ? Colors.white24 : Colors.black12,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _SideGame(
                        label: 'Private',
                        detail: 'Room code',
                        icon: Icons.vpn_key_rounded,
                        color: const Color(0xffd9a7ff),
                        palette: palette,
                        onPlay: () => _showPrivateRoomSheet(context, state),
                      ),
                    ),
                    _separator,
                    Expanded(
                      child: _SideGame(
                        label: 'Snakes',
                        detail: '& Ladders',
                        icon: Icons.stairs_rounded,
                        color: const Color(0xff84ffbd),
                        palette: palette,
                        onPlay: () => _showSnakesBoardSheet(context, state),
                      ),
                    ),
                    _separator,
                    Expanded(
                      child: _SideGame(
                        label: 'Offline',
                        detail: 'Solo vs Bot',
                        icon: Icons.smart_toy_rounded,
                        color: _sun,
                        palette: palette,
                        onPlay: () => state.startOfflineMatch('classic_2p'),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: gap),
            ],
          ),
        ),
      );
    },
  );
  Widget get _separator => VerticalDivider(
    indent: 12,
    endIndent: 12,
    width: 1,
    color: palette.dark ? Colors.white24 : Colors.black12,
  );
}

class _Showcase extends StatelessWidget {
  const _Showcase({required this.state, required this.pulse});
  final AppState state;
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = box.maxWidth, h = box.maxHeight;
      final tight = h < 170;
      final badge = (w * .21).clamp(67.0, 104.0);
      final badgeHeight = math.min(h * .46, 100.0);
      final collection = state.season;
      final rewards = [
        _RewardShortcut(
          label: state.canClaimDailyReward
              ? 'Daily +${state.dailyRewardAmount}'
              : 'Claimed',
          art: 'crown_chest',
          marker: state.canClaimDailyReward ? null : '✓',
          onTap: () => showDailyReward(context, state),
        ),
        _RewardShortcut(
          label: 'Missions',
          art: 'firework_castle',
          marker: '${collection.completed}/3',
          onTap: () => showSeason(context, state),
        ),
        _RewardShortcut(
          label: 'Season Cup',
          art: 'victory_parade',
          marker: collection.cupOver
              ? (collection.eliminated ? null : '✓')
              : collection.round == 0
              ? null
              : '${collection.round}/3',
          onTap: () => showSeason(context, state, cup: true),
        ),
        _RewardShortcut(
          label: 'Gift Shop',
          art: 'coin_ship',
          onTap: () => _showGiftShopSheet(context, state),
        ),
      ];
      if (tight)
        return Column(
          children: [
            const Expanded(child: _Wordmark()),
            SizedBox(
              height: math.min(h * .58, 78.0),
              child: Row(
                children: [for (final r in rewards) Expanded(child: r)],
              ),
            ),
            const SizedBox(height: 6),
          ],
        );
      final top = math.min(h * .3, 94.0);
      final artWidth = math.min(w - badge * 1.6, (h - top) * 1.5);
      return Stack(
        children: [
          Positioned(
            top: 0,
            left: w * .12,
            width: w * .76,
            height: top,
            child: const _Wordmark(),
          ),
          Positioned(
            top: top * .88,
            bottom: h * .025,
            left: (w - artWidth) / 2,
            width: artWidth,
            child: _RoyalStage(pulse: pulse, state: state),
          ),
          for (int i = 0; i < 4; i++)
            Positioned(
              top:
                  top * .72 +
                  (i % 2) * math.min((h - top * .72) * .5, badgeHeight + 10),
              left: i < 2 ? 3 : null,
              right: i >= 2 ? 3 : null,
              width: badge,
              height: math.min(badgeHeight, (h - top * .72) * .5),
              child: rewards[i],
            ),
        ],
      );
    },
  );
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();
  @override
  Widget build(BuildContext context) {
    Widget word(String text, Color light, Color dark) {
      const base = TextStyle(
        fontSize: 56,
        letterSpacing: -2.5,
        height: 1.12,
        fontWeight: FontWeight.w900,
        fontStyle: FontStyle.italic,
      );
      return Stack(
        children: [
          Text(
            text,
            style: base.copyWith(
              foreground: Paint()
                ..color = const Color(0xff300948)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 8
                ..strokeJoin = StrokeJoin.round,
              shadows: const [
                Shadow(color: Color(0xff921950), offset: Offset(0, 6)),
                Shadow(
                  color: Colors.black,
                  blurRadius: 10,
                  offset: Offset(0, 10),
                ),
              ],
            ),
          ),
          ShaderMask(
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [light, light, dark],
              stops: const [0, .45, 1],
            ).createShader(bounds),
            child: Text(text, style: base.copyWith(color: Colors.white)),
          ),
        ],
      );
    }

    return Semantics(
      label: 'Ludo Cheer',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: 335,
            height: 91,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Positioned(
                  left: 111,
                  top: 1,
                  child: Transform.rotate(
                    angle: -.22,
                    child: CustomPaint(
                      size: const Size(46, 32),
                      painter: const CheerCrownPainter(),
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  top: 19,
                  right: 10,
                  child: FittedBox(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        word(
                          'Ludo',
                          const Color(0xfffff693),
                          const Color(0xffff8700),
                        ),
                        const SizedBox(width: 10),
                        word('Cheer', Colors.white, const Color(0xffe6c2ff)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoyalStage extends StatelessWidget {
  const _RoyalStage({required this.pulse, required this.state});
  final Animation<double> pulse;
  final AppState state;
  @override
  Widget build(BuildContext context) {
    final still =
        state.reducedMotionEnabled || MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      label: 'How to play',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () async {
          await showPlayLesson(context);
          if (context.mounted) state.markGameTutorialSeen();
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [Color(0xaffc9bff), Color(0x00ff00fd)],
                  radius: .68,
                ),
              ),
            ),
            Align(
              alignment: const Alignment(0, .85),
              child: FractionallySizedBox(
                heightFactor: .83,
                child: Image.asset(
                  _art('home_royal_board_cutout'),
                  fit: BoxFit.contain,
                ),
              ),
            ),
            Align(
              alignment: const Alignment(.2, -.94),
              child: FractionallySizedBox(
                heightFactor: .59,
                child: AnimatedBuilder(
                  animation: still
                      ? const AlwaysStoppedAnimation<double>(0)
                      : pulse,
                  child: Image.asset(_art('game_mascot'), fit: BoxFit.contain),
                  builder: (_, child) => Transform.translate(
                    offset: Offset(0, -pulse.value * 3 * (still ? 0 : 1)),
                    child: Transform.rotate(
                      angle: still ? 0 : (pulse.value - .5) * .08,
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RewardShortcut extends StatelessWidget {
  const _RewardShortcut({
    required this.label,
    required this.art,
    required this.onTap,
    this.marker,
  });
  final String label, art;
  final String? marker;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
        child: Column(
          children: [
            Expanded(
              child: AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  clipBehavior: Clip.none,
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xffffecad), Color(0xffcf782b)],
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0xbb170522),
                            offset: Offset(0, 4),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: ClipOval(
                          child: Image.asset(
                            _art('gift_$art', 'webp'),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    if (marker != null)
                      Positioned(
                        right: -3,
                        bottom: -1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xffbe2760),
                            border: Border.all(color: Colors.white, width: 1.2),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            child: Text(
                              marker!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: LocalizedText(
                label,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  shadows: _legible,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _QuickPlay extends StatelessWidget {
  const _QuickPlay({required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) => _PlayButton(
    onPlay: () => state.startSpecialMatch(AppState.quickLudoMode),
    warm: true,
    colors: const [Color(0xffffe675), Color(0xffffaf2b)],
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Flexible(
            flex: 3,
            child: Transform.rotate(
              angle: -.22,
              child: FittedBox(
                child: DiceWidget(size: 70, value: 5, skin: state.diceSkin),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            flex: 8,
            child: FittedBox(
              fit: BoxFit.contain,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const LocalizedText(
                    'Quick Ludo',
                    style: TextStyle(
                      fontSize: 29,
                      fontWeight: FontWeight.w900,
                      color: Color(0xff43133c),
                      height: 1.05,
                      letterSpacing: -.7,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const LocalizedText(
                    '5 min • 2 tokens',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(0xff632444),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          const Flexible(
            flex: 2,
            child: FittedBox(
              child: Icon(
                Icons.play_circle_fill_rounded,
                color: Color(0xff551446),
                size: 44,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _PlayButton extends StatefulWidget {
  const _PlayButton({
    required this.colors,
    required this.child,
    required this.onPlay,
    this.warm = false,
  });
  final bool warm;
  final List<Color> colors;
  final Widget child;
  final VoidCallback onPlay;
  @override
  State<_PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<_PlayButton> {
  bool down = false;
  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.warm ? 25 : 20);
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => down = true),
        onTapUp: (_) => setState(() => down = false),
        onTapCancel: () => setState(() => down = false),
        onTap: () {
          SoundService.tap();
          widget.onPlay();
        },
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 80),
          margin: EdgeInsets.only(top: down ? 4 : 0, bottom: down ? 0 : 4),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: widget.warm
                  ? const Color(0xfffff3b5)
                  : const Color(0x80ffffff),
              width: widget.warm ? 2.4 : 1.3,
            ),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: widget.colors,
            ),
            boxShadow: [
              BoxShadow(
                color: widget.warm
                    ? const Color(0xffa84f0c)
                    : Color.lerp(widget.colors.last, Colors.black, .34)!,
                offset: Offset(0, down ? 1 : 5),
              ),
              const BoxShadow(
                color: Color(0x99140922),
                offset: Offset(0, 7),
                blurRadius: 8,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(child: CustomPaint(painter: _Gloss())),
                widget.child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Gloss extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawPath(
      Path()
        ..lineTo(w, 0)
        ..lineTo(w, h * .22)
        ..quadraticBezierTo(w * .58, h * .27, 0, h * .72)
        ..close(),
      Paint()..color = const Color(0x1cffffff),
    );
    canvas.drawLine(
      Offset(w * .18, 3),
      Offset(w * .64, 3),
      Paint()
        ..strokeCap = StrokeCap.round
        ..color = Colors.white38
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_Gloss old) => false;
}

class _ClassicTile extends StatelessWidget {
  const _ClassicTile({
    required this.label,
    required this.detail,
    required this.colors,
    required this.pawns,
    required this.onPlay,
    this.teams = false,
  });
  final String label, detail;
  final List<Color> colors;
  final List<String> pawns;
  final bool teams;
  final VoidCallback onPlay;
  @override
  Widget build(BuildContext context) => _PlayButton(
    colors: colors,
    onPlay: onPlay,
    child: LayoutBuilder(
      builder: (context, box) {
        final short = box.maxHeight < 80;
        return Padding(
          padding: EdgeInsets.symmetric(vertical: short ? 2 : 5, horizontal: 6),
          child: Column(
            children: [
              Expanded(
                child: FittedBox(
                  child: SizedBox(
                    width: 132,
                    height: 65,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (teams)
                          const Text(
                            'vs',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                              color: Colors.white,
                              shadows: _legible,
                            ),
                          ),
                        for (int i = 0; i < pawns.length; i++)
                          Positioned(
                            left: teams
                                ? [1.0, 19.0, 75.0, 93.0][i]
                                : pawns.length == 2
                                ? [21.0, 60.0][i]
                                : [6.0, 81.0, 32.0, 57.0][i],
                            bottom: i.isEven && teams ? 6 : 0,
                            width: teams
                                ? 39
                                : pawns.length == 2
                                ? 50
                                : 46,
                            height: teams ? 55 : 62,
                            child: Transform.rotate(
                              angle: teams ? 0 : (i.isEven ? -.11 : .11),
                              child: Image.asset(
                                _art('goti_${pawns[i]}'),
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: LocalizedText(
                  label,
                  style: const TextStyle(
                    height: 1.1,
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    shadows: _legible,
                  ),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: LocalizedText(
                  detail,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: short ? 10 : 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _SideGame extends StatelessWidget {
  const _SideGame({
    required this.label,
    required this.detail,
    required this.color,
    required this.icon,
    required this.onPlay,
    required this.palette,
  });
  final String label, detail;
  final IconData icon;
  final Color color;
  final VoidCallback onPlay;
  final _RushPalette palette;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        SoundService.tap();
        onPlay();
      },
      child: LayoutBuilder(
        builder: (context, box) {
          final tall = box.maxHeight >= 63;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: tall ? 25 : 20,
                    color: palette.dark ? color : Color.lerp(color, _ink, .62),
                  ),
                  LocalizedText(
                    label,
                    style: TextStyle(
                      color: palette.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      height: 1.14,
                    ),
                  ),
                  LocalizedText(
                    detail,
                    style: TextStyle(
                      color: palette.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      height: 1.16,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({
    required this.palette,
    required this.activeIndex,
    required this.onSelect,
  });
  final _RushPalette palette;
  final int activeIndex;
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) {
    const items = [
      ('Shop', Icons.storefront_rounded),
      ('Friends', Icons.group_rounded),
      ('Home', Icons.home_rounded),
      ('Clubs', Icons.shield_rounded),
      ('Rewards', Icons.redeem_rounded),
    ];
    return Container(
      height: MediaQuery.sizeOf(context).height < 650 ? 59 : 70,
      decoration: BoxDecoration(
        color: palette.dark ? const Color(0xff1e0f35) : const Color(0xfffff6fa),
        border: Border(
          top: BorderSide(
            color: palette.dark ? Colors.white24 : Colors.black12,
          ),
        ),
      ),
      child: Row(
        children: [
          for (final (index, item) in items.indexed)
            Expanded(
              child: Semantics(
                button: true,
                selected: activeIndex == index,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelect(index),
                  child: Builder(
                    builder: (context) {
                      final selected = index == activeIndex;
                      final color = selected
                          ? (palette.dark ? _sun : const Color(0xff872468))
                          : palette.muted;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        decoration: BoxDecoration(
                          gradient: selected
                              ? LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    palette.gold.withAlpha(55),
                                    palette.gold.withAlpha(0),
                                  ],
                                )
                              : null,
                          border: Border(
                            top: BorderSide(
                              color: selected
                                  ? palette.gold
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(6, 4, 6, 5),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    item.$2,
                                    color: color,
                                    size: selected ? 30 : 26,
                                  ),
                                  LocalizedText(
                                    item.$1,
                                    style: TextStyle(
                                      color: color,
                                      fontWeight: selected
                                          ? FontWeight.w900
                                          : FontWeight.w600,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
