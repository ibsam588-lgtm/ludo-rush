import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../data/profile_catalog.dart';
import '../data/token_style.dart';
import '../data/economy.dart';
import '../widgets/bot_difficulty_picker.dart';
import '../widgets/match_rules_sheet.dart';
import '../models/game_snapshot.dart';
import '../models/season_progress.dart';
import '../widgets/play_lesson.dart';
import '../models/match_rewards.dart';
import '../models/match_history_entry.dart';
import '../services/app_platform_service.dart';
import '../services/app_store_release_service.dart';
import '../services/prefs_service.dart';
import '../services/play_games_service.dart';
import '../services/review_prompt_policy.dart';
import '../services/sound_service.dart';
import '../services/soundtrack_service.dart';
import '../services/websocket_service.dart';
import '../services/voice_chat_service.dart';
import '../widgets/table_invites.dart';

class _MusicObserver extends NavigatorObserver {
  _MusicObserver(this.onPage);
  final ValueChanged<String?> onPage;
  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    if (topRoute is PageRoute) onPage(topRoute.settings.name);
  }
}

enum DailyRewardResult { claimed, alreadyClaimed, unavailable }

class SocialPlayer {
  final String id;
  final String displayName;
  final int rating;

  const SocialPlayer({
    required this.id,
    required this.displayName,
    required this.rating,
  });

  factory SocialPlayer.fromJson(Map<String, dynamic> json) => SocialPlayer(
        id: json['id'] as String? ?? '',
        displayName: json['displayName'] as String? ?? 'Player',
        rating: (json['rating'] as num?)?.toInt() ?? 1000,
      );
}

class ClubSummary {
  final String id;
  final String name;
  final String tag;
  final String description;
  final int minimumRating;
  final int memberCount;
  final int ratingTotal;
  final int contribution;

  const ClubSummary({
    required this.id,
    required this.name,
    required this.tag,
    required this.description,
    required this.minimumRating,
    required this.memberCount,
    required this.ratingTotal,
    this.contribution = 0,
  });

  factory ClubSummary.fromJson(Map<String, dynamic> json) => ClubSummary(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? 'Club',
        tag: json['tag'] as String? ?? '',
        description: json['description'] as String? ?? '',
        minimumRating: (json['minimumRating'] as num?)?.toInt() ?? 0,
        memberCount: (json['memberCount'] as num?)?.toInt() ?? 0,
        ratingTotal: (json['ratingTotal'] as num?)?.toInt() ?? 0,
        contribution: (json['contribution'] as num?)?.toInt() ?? 0,
      );
}

class FriendChatMessage {
  final String id;
  final String senderId;
  final String senderName;
  final String message;
  final int createdAt;

  const FriendChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.message,
    required this.createdAt,
  });

  factory FriendChatMessage.fromJson(Map<String, dynamic> json) =>
      FriendChatMessage(
        id: json['id'] as String? ?? '',
        senderId: json['senderId'] as String? ?? '',
        senderName: json['senderName'] as String? ?? 'Player',
        message: json['message'] as String? ?? '',
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      );
}

class ReceivedFriendGift {
  final String id;
  final String giftId;
  final String senderName;
  final int createdAt;

  const ReceivedFriendGift({
    required this.id,
    required this.giftId,
    required this.senderName,
    required this.createdAt,
  });

  factory ReceivedFriendGift.fromJson(Map<String, dynamic> json) =>
      ReceivedFriendGift(
        id: json['id'] as String? ?? '',
        giftId: json['giftId'] as String? ?? 'gift',
        senderName: json['senderName'] as String? ?? 'Friend',
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      );
}

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  static final String _appSessionId =
      DateTime.now().toUtc().microsecondsSinceEpoch.toString();
  static const String _configuredBackendUrl = String.fromEnvironment(
    'BACKEND_URL',
    defaultValue: 'https://ludo-rush-backend.ibsam588.workers.dev',
  );
  static const String _sandboxBackendUrl = String.fromEnvironment(
    'IOS_SANDBOX_BACKEND_URL',
    defaultValue: 'https://ludo-cheer-ios-beta.ibsam588.workers.dev',
  );
  String _backendUrl = _configuredBackendUrl;
  Map<String, dynamic>? _storeAccountContext;
  Future<String?>? _storeAccountFuture;
  static const String snakesLaddersMode = 'snakes_ladders';
  static const String quickLudoMode = GameSnapshot.quickMode;
  static const String teamLudoMode = GameSnapshot.teamMode;

  @visibleForTesting
  static bool shouldForceUpdate({
    required bool forceEnabled,
    required int buildNumber,
    required int minimumBuildNumber,
  }) =>
      forceEnabled &&
      buildNumber > 0 &&
      minimumBuildNumber > 0 &&
      buildNumber < minimumBuildNumber;
  static const int _yardProgress = -1;
  static const int _classicFinishProgress = 57;
  static const int _snakeFinishProgress = 100;
  static const int _classicTrackLength = 52;
  // Must match the backend rules (rules.ts): START_OFFSETS and
  // SAFE_TRACK_INDEXES, so online and offline games agree on where pieces
  // stand and which cells are capture-safe.
  static const List<int> _localStartOffsets = [1, 14, 27, 40];
  static const Set<int> _localSafeTrackIndexes = {1, 9, 14, 22, 27, 35, 40, 48};
  static const Map<int, int> _snakeLadders = {
    6: 26,
    23: 37,
    48: 68,
    65: 85,
    79: 99,
  };
  static const Map<int, int> _snakeDrops = {
    47: 13,
    57: 35,
    84: 64,
    93: 68,
  };
  static const Map<String, int> _diceUnlockWins = {
    'classic': 0,
    'royal': 3,
    'neon': 5,
    'emerald': 8,
  };
  static const Map<String, int> _boardUnlockWins = {
    'carnival': 0,
    'classic': 2,
    'royal': 6,
    'jungle': 10,
    'ocean': 0,
    'astral': 4,
    'volcano': 8,
  };
  static const Map<String, String> _premiumDicePrices = {
    'ruby': '0.99 USD',
    'cosmic': '1.99 USD',
  };
  static const Map<String, String> _premiumBoardPrices = {
    'neon': '1.99 USD',
  };

  final PrefsService _prefs;
  late final ReviewPromptPolicy _reviewPromptPolicy = ReviewPromptPolicy(
    store: _prefs,
    appSessionId: _appSessionId,
    now: () async => DateTime.now(),
    requestReview: AppPlatformService.requestInAppReview,
  );
  final WebSocketService _ws;
  late final VoiceChatService voiceChat = VoiceChatService(_ws)
    ..addListener(() {
      unawaited(_soundtrack.setDucked(voiceChat.joined));
      notifyListeners();
    });
  final SoundtrackService _soundtrack = SoundtrackService();
  String? _musicPage;
  late final NavigatorObserver musicObserver = _MusicObserver((name) {
    if (_disposed) return;
    _musicPage = name;
    unawaited(_soundtrack.configure(track: activeTrack, enabled: musicEnabled));
  });
  String get activeTrack => SoundtrackCatalog.forPage(soundtrackId, _musicPage,
      won: lastSnapshot?.didWin(playerId) ?? false);

  // Identity
  String? playerId;
  String? authToken;
  String _displayName = PrefsService.guestName;
  bool _displayNameChosen = false;

  static bool _legacyGuestName(String name) =>
      name == 'Ludo Player' || name == 'Ibsam';

  String get displayName => _displayName;
  set displayName(String value) {
    final name = value.trim();
    _displayName =
        name.isEmpty || (!_displayNameChosen && _legacyGuestName(name))
            ? PrefsService.guestName
            : name;
  }

  bool get isGuest =>
      !_displayNameChosen && displayName == PrefsService.guestName;

  String countryCode = 'US';
  int avatarPreset = 0;
  bool _rulesOpen = false;
  int age = 0;
  String? avatarImagePath;
  int coins = GameEconomy.startingCoins;
  int energy = GameEconomy.startingEnergy;
  int rating = 1000;
  int gamesPlayed = 0;
  int wins = 0;
  int claimedGoldChests = 0;
  bool isDarkMode = true;
  String matchDifficulty = 'medium';
  String ludoBoardTheme = 'carnival';
  String snakesBoardTheme = 'carnival';
  String diceSkin = 'classic';
  TokenStyle tokenStyle = TokenStyle.classic;
  bool autoRollEnabled = false;
  String soundtrackId = SoundtrackCatalog.defaultId;
  bool musicEnabled = true;
  bool soundEffectsEnabled = true;
  bool hapticsEnabled = true;
  bool reducedMotionEnabled = false;
  bool highContrastEnabled = false;
  bool largeTextEnabled = false;
  // Defaults to seen for lightweight tests that construct AppState without
  // init(); real installs load the persisted first-match flag in init().
  bool gameTutorialSeen = true;
  bool snakesTutorialSeen = true;
  String lastDailyRewardDate = '';
  String? _dailyRewardOwner;
  Future<DailyRewardResult>? _pendingDailyReward;
  Timer? _rewardReset;
  int _rewardRevision = 0;
  bool startChoiceSeen = false;
  bool socialLoading = false;
  String socialError = '';
  List<SocialPlayer> friends = const [];
  List<SocialPlayer> recentOpponents = const [];
  List<SocialPlayer> incomingFriendRequests = const [];
  List<SocialPlayer> outgoingFriendRequests = const [];
  List<FriendChatMessage> friendMessages = const [];
  List<ReceivedFriendGift> receivedFriendGifts = const [];
  List<ClubSummary> clubs = const [];
  List<MatchHistoryEntry> matchHistory = const [];
  ClubSummary? currentClub;
  Set<String> ownedProductIds = const {};
  bool economySynced = false;
  int _availableGoldChests = 0;

  // Match state
  GameSnapshot? lastSnapshot;
  String statusText = 'Welcome!';
  bool connecting = false;
  bool currentMatchIsBot = false;
  bool localMatchActive = false;
  bool isSpectator = false;
  SocketConnectionPhase roomConnectionPhase = SocketConnectionPhase.idle;
  String pendingMatchMode = 'classic_2p';
  String? privateInviteCode;
  bool get privateRoomsUseBeta => _backendUrl == _sandboxBackendUrl;
  late final TableInvites tables = TableInvites(this);
  Map<String, String> friendPresence = const {};

  void updateFriendPresence(Map<String, String> latest) {
    if (_disposed || mapEquals(friendPresence, latest)) return;
    friendPresence = latest;
    notifyListeners();
  }

  Future<Map<String, dynamic>> tableRequest(
    String path,
    Map<String, dynamic> data,
  ) =>
      _requestJson('POST', '/api/v1/social/$path', body: data);

  bool get canJoinTable =>
      !_disposed &&
      !connecting &&
      (lastSnapshot == null || lastSnapshot?.status == 'finished') &&
      !forceUpdateRequired;

  void replayBotTable() {
    final previous = lastSnapshot;
    if (!canJoinTable ||
        previous == null ||
        isCupMatch ||
        isSpectator ||
        !currentMatchIsBot) return;
    pendingMatchMode = previous.mode;
    _resetLiveMatch();
    _startLocalBotMatch(previous.mode,
        reason: 'Rematch ready. Roll when it is your turn.');
    clearTransientUi();
    navigatorKey.currentState?.pushNamedAndRemoveUntil(
      '/game',
      (route) => const {'/', '/home'}.contains(route.settings.name),
    );
  }

  void openReservedTable(Map<String, dynamic> result) {
    if (!canJoinTable || result['status'] != 'matched') return;
    final socket = result['socketUrl'] as String?;
    final mode = result['mode'] as String?;
    if (socket == null || mode == null || !socket.startsWith('/api/v1/rooms/'))
      return;
    markStartChoiceSeen();
    pendingMatchMode = mode;
    fallbackBotStarted = false;
    currentMatchIsBot = false;
    _resetLiveMatch();
    connecting = true;
    _connectWs(socket, reserved: true);
    clearTransientUi();
    navigatorKey.currentState?.pushNamedAndRemoveUntil(
      '/game',
      (route) => const {'/', '/home'}.contains(route.settings.name),
    );
  }

  bool fallbackBotStarted = false;
  bool backendOnline = false;
  bool updateCheckInProgress = false;
  bool updateCheckComplete = false;
  bool updateCheckFailed = false;
  bool forceUpdateRequired = false;
  String installedVersionName = '';
  int installedBuildNumber = 0;
  int minimumRequiredBuildNumber = 0;
  int latestAvailableBuildNumber = 0;
  String latestAvailableVersionName = '';
  String? lastReactionText;
  bool lastReactionIsEmoji = false;
  String? lastReactionPlayerId;
  int reactionSequence = 0;
  String forceUpdateMessage =
      'A newer version of Ludo Cheer is required to keep matchmaking, rewards, and game rules in sync.';
  String forceUpdateUrl = AppPlatformService.storeListing;
  bool forceUpdateByStoreVersion = false;
  String get forceUpdateStoreName => AppPlatformService.isIOS
      ? (Uri.tryParse(forceUpdateUrl)?.path.contains('/testflight/') == true
          ? 'TestFlight'
          : 'App Store')
      : 'Play Store';
  static const Duration _matchmakingPollInterval = Duration(milliseconds: 800);
  static const int _ludoMatchmakingPollAttempts = 10;
  static const int _snakesMatchmakingPollAttempts = 5;
  int _pollAttempts = 0;
  int _matchGeneration = 0;
  String? _matchmakingTicketId;
  bool _disposed = false;
  Timer? _resultsTimer;
  final http.Client _matchmakingClient;

  bool _isCurrentSearch(int generation) =>
      !_disposed && connecting && generation == _matchGeneration;
  final math.Random _rng;
  Timer? _localBotTimer;
  Timer? _quickMatchTimer;
  Timer? _matchmakingTimer;
  Timer? _autoRollTimer;
  Timer? _autoMoveTimer;
  Timer? _roomReadyTimer;
  Future<void>? _authenticationFuture;
  bool _lifecycleObserverRegistered = false;

  // Roll state (mirrors Java lastRollValue / lastRollPlayerId)
  int lastRollValue = 0;
  String? lastRollPlayerId;
  int lastRollSequence = 0;
  bool _matchResultTracked = false;
  MatchRewards? lastMatchRewards;
  SeasonCheckpoint? _seasonAtStart;

  // Navigation
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  // WS message subscription
  StreamSubscription<dynamic>? _wsSub;
  StreamSubscription<bool>? _wsConnectionSub;
  StreamSubscription<SocketConnectionPhase>? _wsPhaseSub;
  final List<String> _diagnosticEvents = [];

  List<String> get diagnosticEvents =>
      List.unmodifiable(_diagnosticEvents.reversed);
  bool get isRoomConnected => localMatchActive || _ws.isConnected;
  String get roomConnectionLabel => localMatchActive
      ? 'Local game'
      : switch (roomConnectionPhase) {
          SocketConnectionPhase.connected =>
            isSpectator ? 'Watching live' : 'Live',
          SocketConnectionPhase.reconnecting => 'Reconnecting',
          SocketConnectionPhase.connecting => 'Connecting',
          SocketConnectionPhase.idle => 'Offline',
        };

  AppState(this._prefs,
      {math.Random? random,
      http.Client? matchmakingClient,
      WebSocketService? webSocketService})
      : _ws = webSocketService ?? WebSocketService(),
        _rng = random ?? math.Random(),
        _matchmakingClient = matchmakingClient ?? http.Client();

  Future<void> init() async {
    if (!_lifecycleObserverRegistered) {
      WidgetsBinding.instance.addObserver(this);
      _lifecycleObserverRegistered = true;
    }
    if (AppPlatformService.isIOS) {
      try {
        _storeAccountContext = await AppPlatformService.storeAccountContext()
            .timeout(const Duration(seconds: 10));
        if (_storeAccountContext?['environment'] != 'Production') {
          _backendUrl = _sandboxBackendUrl;
        }
      } catch (_) {
        // Unknown store context stays outside the live economy. Free play
        // remains available; paid checkout requires verified store identity.
        _backendUrl = _sandboxBackendUrl;
      }
      if (_prefs.accountBackend != null &&
          _prefs.accountBackend != _backendUrl) {
        _prefs.playerId = null;
        _prefs.authToken = null;
        _prefs.activeRoomSocketPath = null;
      }
      _prefs.accountBackend = _backendUrl;
    }
    playerId = _prefs.playerId;
    authToken = _prefs.authToken;
    _displayNameChosen = _prefs.displayNameChosen;
    displayName = _prefs.displayName;
    if (displayName != _prefs.displayName) _prefs.displayName = displayName;
    countryCode = _prefs.countryCode;
    avatarPreset =
        _prefs.avatarPreset.clamp(0, profileAvatarCatalog.length - 1);
    age = _prefs.age;
    avatarImagePath = _prefs.avatarImagePath;
    coins = _prefs.coins;
    energy = _prefs.energy;
    rating = _prefs.rating;
    gamesPlayed = _prefs.gamesPlayed;
    wins = _prefs.wins;
    claimedGoldChests = _prefs.claimedGoldChests;
    isDarkMode = _prefs.isDarkMode;
    matchDifficulty = _normalizeDifficulty(_prefs.matchDifficulty);
    ludoBoardTheme = _normalizeLudoBoardTheme(_prefs.ludoBoardTheme);
    snakesBoardTheme = _normalizeSnakesBoardTheme(_prefs.snakesBoardTheme);
    diceSkin = _normalizeDiceSkin(_prefs.diceSkin);
    tokenStyle = TokenStyle.fromPreference(_prefs.tokenStyle);
    autoRollEnabled = _prefs.autoRollEnabled;
    final storedSoundtrackId = _prefs.soundtrackId;
    soundtrackId = SoundtrackCatalog.normalize(storedSoundtrackId);
    if (soundtrackId != storedSoundtrackId) {
      _prefs.soundtrackId = soundtrackId;
    }
    musicEnabled = _prefs.musicEnabled;
    soundEffectsEnabled = _prefs.soundEffectsEnabled;
    hapticsEnabled = _prefs.hapticsEnabled;
    reducedMotionEnabled = _prefs.reducedMotionEnabled;
    highContrastEnabled = _prefs.highContrastEnabled;
    largeTextEnabled = _prefs.largeTextEnabled;
    gameTutorialSeen = _prefs.gameTutorialSeen;
    snakesTutorialSeen = _prefs.snakesTutorialSeen;
    try {
      final history = jsonDecode(_prefs.matchHistoryJson) as List<dynamic>;
      matchHistory = history
          .whereType<Map<String, dynamic>>()
          .map(MatchHistoryEntry.fromJson)
          .toList(growable: false);
    } catch (_) {
      matchHistory = const [];
    }
    SoundService.configure(
      sound: soundEffectsEnabled,
      haptics: hapticsEnabled,
    );
    if (!isBoardThemePremium(ludoBoardTheme) &&
        !isBoardThemeUnlocked(ludoBoardTheme)) {
      ludoBoardTheme = 'carnival';
      _prefs.ludoBoardTheme = ludoBoardTheme;
    }
    if (!isBoardThemePremium(snakesBoardTheme) &&
        !isBoardThemeUnlocked(snakesBoardTheme)) {
      snakesBoardTheme = 'carnival';
      _prefs.snakesBoardTheme = snakesBoardTheme;
    }
    if (!isDiceSkinPremium(diceSkin) && !isDiceSkinUnlocked(diceSkin)) {
      diceSkin = 'classic';
      _prefs.diceSkin = diceSkin;
    }
    lastDailyRewardDate = _prefs.lastDailyRewardDate;
    _dailyRewardOwner = _prefs.dailyRewardOwner;
    _lastStreakDay = _prefs.streakDay.clamp(1, 7);
    _notifyAtDailyReset();
    startChoiceSeen = _prefs.startChoiceSeen;
    unawaited(_soundtrack.configure(
      track: activeTrack,
      enabled: musicEnabled,
    ));

    // Shared WS service identity
    _ws.playerId = playerId;
    _ws.displayName = displayName;
    _ws.authToken = authToken;

    await checkForForcedUpdate(notify: AppPlatformService.isIOS);
    if (updateCheckComplete && !forceUpdateRequired) {
      _ensurePlayerIdentity();
      unawaited(_initializeOnlineIdentity());
      tables.start();
    }
    _healthCheck();
  }

  Future<void> _initializeOnlineIdentity() async {
    await _ensureAuthenticatedIdentity();
    if (authToken == null || authToken!.isEmpty) return;
    await syncSocialProfile(notify: false);
    await refreshSocial();
    await _restoreActiveRoom();
  }

  @override
  void dispose() {
    _disposed = true;
    tables.dispose();
    _rewardReset?.cancel();
    _matchGeneration++;
    _quickMatchTimer?.cancel();
    _quickMatchTimer = null;
    _resultsTimer?.cancel();
    _matchmakingClient.close();
    if (_lifecycleObserverRegistered) {
      WidgetsBinding.instance.removeObserver(this);
      _lifecycleObserverRegistered = false;
    }
    _matchmakingTimer?.cancel();
    _localBotTimer?.cancel();
    _autoRollTimer?.cancel();
    _wsSub?.cancel();
    _autoMoveTimer?.cancel();
    _roomReadyTimer?.cancel();
    _wsConnectionSub?.cancel();
    _wsPhaseSub?.cancel();
    _ws.dispose();
    voiceChat.dispose();
    unawaited(_soundtrack.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    tables.lifecycle(state);
    if (state == AppLifecycleState.resumed) {
      unawaited(_soundtrack.resumeAfterLifecycle());
      return;
    }
    if (state == AppLifecycleState.paused) unawaited(voiceChat.leave());
    unawaited(_soundtrack.pauseForLifecycle());
  }

  void _healthCheck() {
    http.get(Uri.parse('$_backendUrl/health')).then((r) {
      backendOnline = r.statusCode < 400;
    }).catchError((_) {
      backendOnline = false;
      _recordDiagnostic('health', 'Backend health check failed');
    });
  }

  void _recordDiagnostic(String category, String message) {
    final stamp = DateTime.now().toUtc().toIso8601String();
    _diagnosticEvents.add('$stamp [$category] $message');
    if (_diagnosticEvents.length > 40) _diagnosticEvents.removeAt(0);
  }

  String diagnosticsSummary() => [
        'Ludo Cheer diagnostics',
        'Player: ${playerId ?? 'unassigned'}',
        'Mode: ${lastSnapshot?.mode ?? pendingMatchMode}',
        'Room: ${lastSnapshot?.roomId ?? 'none'}',
        'Connection: $roomConnectionLabel',
        'Backend health: ${backendOnline ? 'online' : 'unavailable'}',
        'Recent events:',
        ...diagnosticEvents.take(12),
      ].join('\n');

  Future<void> checkForForcedUpdate({bool notify = true}) async {
    if (AppPlatformService.isIOS && updateCheckInProgress) return;
    updateCheckInProgress = true;
    updateCheckFailed = false;
    if (notify) notifyListeners();

    final publicIos = AppPlatformService.isIOS &&
        _storeAccountContext?['environment'] == 'Production';
    final previouslyRequiredVersion =
        forceUpdateByStoreVersion ? latestAvailableVersionName : null;
    Future<String?>? publicVersion;
    try {
      if (kIsWeb) {
        installedVersionName = 'web-preview';
        installedBuildNumber = 1;
        minimumRequiredBuildNumber = 1;
        latestAvailableBuildNumber = 1;
        latestAvailableVersionName = 'web-preview';
        forceUpdateRequired = false;
        updateCheckComplete = true;
        updateCheckFailed = false;
        return;
      }

      final packageInfo = await AppPlatformService.getVersionInfo();
      final buildNumber = packageInfo.buildNumber;
      installedVersionName = packageInfo.versionName;
      installedBuildNumber = buildNumber;
      if (publicIos) publicVersion = _latestCompatibleAppStoreVersion();

      final uri = Uri.parse('$_backendUrl/api/v1/app/config').replace(
        queryParameters: {
          'platform': AppPlatformService.platformName,
          'build': buildNumber.toString(),
          'version': packageInfo.versionName,
        },
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 5));
      if (response.statusCode >= 400) {
        updateCheckFailed = !updateCheckComplete;
        return;
      }

      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final minimum = _readInt(body['minimumBuildNumber'], fallback: 0);
      final latest = _readInt(body['latestBuildNumber'], fallback: minimum);
      final updateUrl = (body['updateUrl'] as String? ?? '').trim();
      final message = (body['message'] as String? ?? '').trim();
      final latestVersion = (body['latestVersionName'] as String? ?? '').trim();
      final forceEnabled = body['forceUpdate'] == true;

      minimumRequiredBuildNumber = minimum;
      latestAvailableBuildNumber = latest;
      latestAvailableVersionName = latestVersion;
      forceUpdateUrl =
          updateUrl.isEmpty ? AppPlatformService.storeListing : updateUrl;
      if (message.isNotEmpty) forceUpdateMessage = message;
      forceUpdateRequired = shouldForceUpdate(
        forceEnabled: forceEnabled,
        buildNumber: buildNumber,
        minimumBuildNumber: minimum,
      );
      forceUpdateByStoreVersion = false;
      updateCheckComplete = true;
      updateCheckFailed = false;
    } catch (_) {
      updateCheckFailed = !updateCheckComplete;
    } finally {
      if (publicIos) {
        final published = await publicVersion;
        final requiredVersion = published ?? previouslyRequiredVersion;
        if (requiredVersion != null &&
            AppStoreReleaseService.isNewer(
                requiredVersion, installedVersionName)) {
          forceUpdateByStoreVersion = true;
          forceUpdateRequired = true;
          latestAvailableVersionName = requiredVersion;
          forceUpdateUrl = AppPlatformService.appStoreListing;
          forceUpdateMessage =
              'Update Ludo Cheer from the App Store to keep playing.';
        }
        // An outage must not prevent a public user from starting offline play.
        updateCheckComplete = true;
        updateCheckFailed = false;
      }
      updateCheckInProgress = false;
      if (notify) notifyListeners();
    }
  }

  Future<String?> _latestCompatibleAppStoreVersion() async {
    try {
      final context = await AppPlatformService.getAppStoreUpdateContext()
          .timeout(const Duration(seconds: 4));
      final country = context?['countryCode'];
      final systemVersion = context?['systemVersion'];
      if (country is! String ||
          !RegExp(r'^[A-Za-z]{2}$').hasMatch(country) ||
          systemVersion is! String ||
          systemVersion.isEmpty) {
        return null;
      }
      return AppStoreReleaseService.latestVersion(
        countryCode: country,
        systemVersion: systemVersion,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> openForcedUpdateStore() async {
    SoundService.tap();
    final launched = forceUpdateUrl.isNotEmpty
        ? await AppPlatformService.openUrl(forceUpdateUrl)
        : false;
    if (!launched) {
      await AppPlatformService.openUrl(AppPlatformService.storeListing);
    }
  }

  Future<void> _ensureAuthenticatedIdentity() {
    if (authToken != null && authToken!.isNotEmpty) {
      _ws.authToken = authToken;
      return Future<void>.value();
    }
    final active = _authenticationFuture;
    if (active != null) return active;
    final request = _authenticateIdentity();
    _authenticationFuture = request;
    return request.whenComplete(() {
      if (identical(_authenticationFuture, request)) {
        _authenticationFuture = null;
      }
    });
  }

  Future<void> _authenticateIdentity() async {
    try {
      final response = await http
          .post(
            Uri.parse('$_backendUrl/api/v1/auth/guest'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'displayName': displayName,
              'region': matchmakingRegion,
              'countryCode': countryCode,
              'avatarKey': 'preset_$avatarPreset',
              'age': age,
            }),
          )
          .timeout(const Duration(seconds: 7));
      if (response.statusCode >= 400) return;
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final token = (json['token'] as String? ?? '').trim();
      final player = json['player'] as Map<String, dynamic>?;
      if (token.isEmpty || player == null) return;
      authToken = token;
      _prefs.authToken = token;
      _ws.authToken = token;
      _applyPlayer(player);
      if (AppPlatformService.isIOS && _storeAccountContext != null) {
        await _recoverStoreAccount(_storeAccountContext!);
      }
    } catch (_) {
      // Offline play remains available; online actions explain the failure.
    }
  }

  // ── Navigation ─────────────────────────────────────────────────────────────

  void navigateTo(String route, {Object? arguments}) {
    clearTransientUi();
    navigatorKey.currentState?.pushNamed(route, arguments: arguments);
  }

  void replaceWith(String route, {Object? arguments}) {
    clearTransientUi();
    navigatorKey.currentState
        ?.pushReplacementNamed(route, arguments: arguments);
  }

  void goBack() {
    clearTransientUi();
    navigatorKey.currentState?.pop();
  }

  void clearTransientUi() {
    scaffoldMessengerKey.currentState?.clearSnackBars();
  }

  // ── Game actions ───────────────────────────────────────────────────────────

  void rollDice() {
    if (localMatchActive) {
      _rollLocalDice();
      return;
    }
    if (!_canAct()) return;
    if (!_isMyTurn()) {
      _setStatus('Wait for your turn.');
      return;
    }
    if (_hasDiceValue()) {
      _setStatus('Move a highlighted piece first.');
      return;
    }
    SoundService.roll();
    _setStatus('Rolling...');
    _ws.send({'type': 'roll_dice', 'playerId': playerId});
  }

  void movePiece(String pieceId) {
    if (localMatchActive) {
      _moveLocalPiece(pieceId);
      return;
    }
    if (!_canAct()) return;
    if (!_isMyTurn()) {
      _setStatus('Wait for your turn.');
      return;
    }
    if (!_hasDiceValue()) {
      _setStatus('Roll before moving a piece.');
      return;
    }
    final moves = lastSnapshot?.availableMoves ?? [];
    if (!moves.contains(pieceId)) {
      _setStatus('That piece cannot move.');
      return;
    }
    SoundService.move();
    _setStatus('Moving piece...');
    _ws.send({'type': 'move_piece', 'playerId': playerId, 'pieceId': pieceId});
  }

  void moveBestPiece() {
    if (localMatchActive) {
      final moves = lastSnapshot?.availableMoves ?? [];
      if (moves.isEmpty) {
        _setStatus('No legal pieces to move.');
        return;
      }
      _moveLocalPiece(_chooseBest(moves));
      return;
    }
    if (!_canAct()) return;
    final moves = lastSnapshot?.availableMoves ?? [];
    if (moves.isEmpty) {
      _setStatus('No legal pieces to move.');
      return;
    }
    movePiece(_chooseBest(moves));
  }

  void sendReaction(String text, {bool isEmoji = true}) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    if (!localMatchActive && _ws.isConnected) {
      _ws.send({
        'type': 'reaction',
        'playerId': playerId,
        'displayName': displayName,
        'text': clean,
        'isEmoji': isEmoji,
      });
    }
  }

  void fillPrivateBots() {
    final snapshot = lastSnapshot;
    if (privateInviteCode == null ||
        !_ws.isConnected ||
        snapshot?.status != 'waiting' ||
        snapshot?.seats.firstOrNull?.playerId != playerId ||
        (snapshot?.seats.where((seat) => !seat.isBot).length ?? 0) < 2) return;
    _ws.send({'type': 'fill_bots', 'playerId': playerId});
    _setStatus('Starting the match with bots...');
  }

  void resign() {
    SoundService.warning();
    final wasPlaying = lastSnapshot?.status == 'playing';
    if (localMatchActive) {
      if (wasPlaying) _trackResignedMatch();
      _resetLiveMatch();
      _setStatus('Match resigned.');
      return;
    }
    if (playerId != null) {
      _ws.send({'type': 'resign', 'playerId': playerId});
    }
    if (wasPlaying) _trackResignedMatch();
    _resetLiveMatch();
  }

  void _trackResignedMatch() {
    if (_matchResultTracked) return;
    _matchResultTracked = true;
    if (isCupMatch && season.quarter == _cupQuarter) {
      season.eliminated = true;
      _saveSeason();
    }
    final economyEligible = !localMatchActive && !currentMatchIsBot;
    gamesPlayed++;
    if (economyEligible) {
      rating = (rating - 6).clamp(0, 9999);
    }
    _prefs.gamesPlayed = gamesPlayed;
    _prefs.rating = rating;
    if (economyEligible) {
      unawaited(Future<void>.delayed(
        const Duration(milliseconds: 900),
        refreshSocial,
      ));
    }
  }

  // ── Matchmaking ────────────────────────────────────────────────────────────

  Future<void> startQuickMatch(String mode) async {
    if (_disposed || connecting || !await _confirmRules(mode) || _disposed)
      return;
    _startOnlineSearch(mode);
  }

  void _startOnlineSearch(String mode) {
    markStartChoiceSeen();
    _ensurePlayerIdentity();
    pendingMatchMode = mode;
    fallbackBotStarted = false;
    currentMatchIsBot = false;
    _resetLiveMatch();
    final generation = _matchGeneration;
    connecting = true;
    _setStatus('Searching for match...');
    _recordDiagnostic('matchmaking', 'Quick search started for $mode');
    _openMatchmakingScreen();

    if (authToken == null || authToken!.isEmpty) {
      _ensureAuthenticatedIdentity().then((_) {
        if (!_isCurrentSearch(generation)) return;
        if (authToken == null || authToken!.isEmpty) {
          _fallbackToBots();
          return;
        }
        _requestOnlineMatch(mode);
      });
      return;
    }

    _requestOnlineMatch(mode);
  }

  void _requestOnlineMatch(String mode) {
    _pollAttempts = 0;
    _post(
      '/api/v1/matchmaking/quick',
      {
        'playerId': playerId,
        'displayName': displayName,
        'mode': mode,
        'region': matchmakingRegion,
      },
      (j) {
        final status = j['status'] as String? ?? '';
        if (status == 'matched') {
          final socketUrl = j['socketUrl'] as String? ?? '';
          if (socketUrl.isEmpty) {
            _fallbackToBots();
            return;
          }
          _connectWs(socketUrl);
          _recordDiagnostic('matchmaking', 'Matched online for $mode');
          replaceWith('/game');
          return;
        }

        final ticketId = j['ticketId'] as String? ?? '';
        if (status == 'waiting' && ticketId.isNotEmpty) {
          _matchmakingTicketId = ticketId;
          _setStatus('Searching for online players...');
          _pollTicket(ticketId);
          return;
        }
        _fallbackToBots();
      },
      onError: () => _fallbackToBots(),
    );
  }

  void startGuestMatch([String mode = 'classic_2p']) {
    if (isGuest) {
      _prefs.displayName = displayName;
      _ws.displayName = displayName;
    }
    markStartChoiceSeen();
    startQuickMatch(mode);
  }

  void markStartChoiceSeen() {
    if (startChoiceSeen) return;
    startChoiceSeen = true;
    _prefs.startChoiceSeen = true;
    notifyListeners();
  }

  Future<ReviewPromptDecision> recordCompletedMatchForReview({
    required String matchId,
    required bool safeToPrompt,
  }) =>
      _reviewPromptPolicy.recordCompletedMatch(
        matchId: matchId,
        onboardingComplete: startChoiceSeen,
        safeToPrompt: safeToPrompt,
      );

  // A fresh installation can already have an auto-created player ID.
  bool get shouldShowStartChoice =>
      !startChoiceSeen && gamesPlayed == 0 && isGuest;

  Future<void> startBotMatch(String mode) async {
    if (_disposed ||
        connecting ||
        !await _confirmRules(mode, offline: true) ||
        _disposed) {
      return;
    }
    pendingMatchMode = mode;
    fallbackBotStarted = false;
    currentMatchIsBot = true;
    _resetLiveMatch();
    connecting = true;
    _setStatus('Preparing your table...');
    _openMatchmakingScreen();
    _scheduleLocalBotMatch(
      mode,
      reason: _isSnakesLaddersMode(mode)
          ? 'Snakes & Ladders table ready. Roll to climb.'
          : 'Table ready. Roll when it is your turn.',
    );
  }

  SeasonProgress? _season;
  String _seasonOwner = '';
  String? _cupOpponent;
  String? _cupDifficulty;
  int? _cupQuarter;
  bool get isCupMatch => _cupOpponent != null;
  String get activeDifficulty => _cupDifficulty ?? matchDifficulty;
  RankedLeague get league => RankedLeague.forRating(rating);

  SeasonProgress get season {
    final now = DateTime.now().toUtc();
    if (_season == null || _seasonOwner != _rewardAccount) {
      _seasonOwner = _rewardAccount;
      _season = SeasonProgress.load(_prefs.readProgress(_seasonOwner), now);
    } else if (_season!.day != SeasonProgress.utcDay(now)) {
      _season = SeasonProgress.load(_season!.encode(), now);
    }
    return _season!;
  }

  void _saveSeason() => _prefs.saveProgress(_seasonOwner, _season!.encode());

  void _recordCapture(GameSnapshot before, GameSnapshot after) {
    final seat = mySeat;
    if (isSpectator || seat == null) return;
    _seasonAtStart ??= SeasonCheckpoint(season, wins);
    if (season.recordCapture(before, after, seat)) {
      _saveSeason();
    }
  }

  void restartCup() {
    if (!season.cupOver || localMatchActive) return;
    season.restartCup();
    _saveSeason();
    notifyListeners();
  }

  Future<void> startCupRound() async {
    if (_disposed || connecting || localMatchActive || season.cupOver) return;
    const mode = 'classic_2p';
    if (!await _confirmRules(mode, cup: true) || _disposed) return;
    _ensurePlayerIdentity();
    final progress = season;
    if (progress.cupOver || connecting || localMatchActive) return;
    markStartChoiceSeen();
    pendingMatchMode = mode;
    currentMatchIsBot = true;
    _resetLiveMatch();
    _cupOpponent = progress.opponent;
    _cupDifficulty = progress.cupLevel;
    _cupQuarter = progress.quarter;
    _startLocalBotMatch(mode,
        reason:
            '${SeasonProgress.rounds[progress.round]} against $_cupOpponent');
    navigatorKey.currentState?.pushNamedAndRemoveUntil(
        '/game', (route) => const {'/', '/home'}.contains(route.settings.name));
  }

  Future<void> startSpecialMatch(String mode) async {
    assert(mode == quickLudoMode || mode == teamLudoMode);
    var online = false;
    if (_disposed ||
        connecting ||
        !await _confirmRules(mode,
            offline: true, onOnline: (value) => online = value) ||
        _disposed ||
        connecting) return;
    if (online) {
      _startOnlineSearch(mode);
    } else {
      _playOffline(mode);
    }
  }

  Future<void> startOfflineMatch(String mode) async {
    if (_disposed ||
        connecting ||
        !await _confirmRules(mode, offline: true) ||
        _disposed) {
      return;
    }
    _playOffline(mode);
  }

  void _playOffline(String mode) {
    markStartChoiceSeen();
    pendingMatchMode = mode;
    fallbackBotStarted = true;
    currentMatchIsBot = true;
    _resetLiveMatch();
    _startLocalBotMatch(
      mode,
      reason: _isSnakesLaddersMode(mode)
          ? 'Snakes & Ladders ready. Roll to climb.'
          : 'Table ready. Roll when it is your turn.',
    );
    replaceWith('/game');
  }

  Future<void> createPrivateRoom(String mode) async {
    if (_disposed || connecting || !await _confirmRules(mode) || _disposed)
      return;
    markStartChoiceSeen();
    _ensurePlayerIdentity();
    pendingMatchMode = mode;
    fallbackBotStarted = false;
    currentMatchIsBot = false;
    _resetLiveMatch();
    final generation = _matchGeneration;
    connecting = true;
    privateInviteCode = null;
    _setStatus('Creating private room...');
    _openMatchmakingScreen();
    if (authToken == null || authToken!.isEmpty) {
      _ensureAuthenticatedIdentity().then((_) {
        if (!_isCurrentSearch(generation)) return;
        if (authToken == null || authToken!.isEmpty) {
          connecting = false;
          _setStatus(
              'Online sign-in is unavailable. Try again when connected.');
          return;
        }
        _sendCreatePrivateRoom(mode);
      });
      return;
    }
    _sendCreatePrivateRoom(mode);
  }

  void _sendCreatePrivateRoom(String mode) {
    _post(
      '/api/v1/rooms/private',
      {
        'playerId': playerId,
        'displayName': displayName,
        'mode': mode,
        'region': matchmakingRegion,
      },
      (j) {
        final code = (j['code'] as String? ?? '').trim().toUpperCase();
        final socketUrl = j['socketUrl'] as String? ?? '';
        privateInviteCode = code.isEmpty ? null : code;
        if (socketUrl.isEmpty) {
          connecting = false;
          _setStatus(code.isEmpty
              ? 'Private room created.'
              : 'Private room $code created. Share the code.');
          return;
        }
        _connectWs(
          socketUrl,
          readyStatus: code.isEmpty
              ? 'Private room ready. Waiting for players...'
              : 'Share code $code. Waiting for players...',
        );
        replaceWith('/game');
      },
      onError: () {
        connecting = false;
        privateInviteCode = null;
        _setStatus(
            'Could not create a private room. Check your connection and try again.');
      },
    );
  }

  Future<void> joinPrivateRoom(String code) =>
      _joinPrivateRoom(code, fromLink: false);

  Future<void> joinRoomLink(String code) =>
      _joinPrivateRoom(code, fromLink: true);

  Future<void> _joinPrivateRoom(String code, {required bool fromLink}) async {
    if (_disposed || connecting) return;
    final cleanCode = code.trim().toUpperCase();
    if (cleanCode.isEmpty) {
      _setStatus('Enter a private room code.');
      return;
    }
    if (!canJoinTable) return;
    markStartChoiceSeen();
    _ensurePlayerIdentity();
    fallbackBotStarted = false;
    currentMatchIsBot = false;
    _resetLiveMatch();
    final generation = _matchGeneration;
    connecting = true;
    privateInviteCode = cleanCode;
    _setStatus('Joining private room $cleanCode...');
    _openMatchmakingScreen();
    if (authToken == null || authToken!.isEmpty) {
      _ensureAuthenticatedIdentity().then((_) {
        if (!_isCurrentSearch(generation)) return;
        if (authToken == null || authToken!.isEmpty) {
          connecting = false;
          privateInviteCode = null;
          _setStatus(
              'Online sign-in is unavailable. Try again when connected.');
          return;
        }
        _sendJoinPrivateRoom(cleanCode, fromLink: fromLink);
      });
      return;
    }
    _sendJoinPrivateRoom(cleanCode, fromLink: fromLink);
  }

  Future<void> watchPrivateRoom(String code) async {
    if (_disposed || connecting) return;
    final cleanCode = code.trim().toUpperCase();
    if (cleanCode.isEmpty) {
      _setStatus('Enter a private room code.');
      return;
    }
    _ensurePlayerIdentity();
    fallbackBotStarted = false;
    currentMatchIsBot = false;
    _resetLiveMatch();
    final generation = _matchGeneration;
    connecting = true;
    isSpectator = true;
    privateInviteCode = cleanCode;
    _setStatus('Opening live room $cleanCode...');
    _openMatchmakingScreen();
    if (authToken == null || authToken!.isEmpty) {
      await _ensureAuthenticatedIdentity();
      if (!_isCurrentSearch(generation)) return;
    }
    if (authToken == null || authToken!.isEmpty) {
      connecting = false;
      _setStatus('Online sign-in is unavailable. Try again when connected.');
      return;
    }
    _post(
      '/api/v1/rooms/private/join',
      {
        'playerId': playerId,
        'displayName': displayName,
        'code': cleanCode,
        'spectate': true,
      },
      (j) {
        pendingMatchMode = j['mode'] as String? ?? pendingMatchMode;
        final socketUrl = j['socketUrl'] as String? ?? '';
        if (socketUrl.isEmpty) {
          connecting = false;
          _setStatus('This room is not available to watch.');
          return;
        }
        _connectWs(socketUrl,
            readyStatus: 'Watching room $cleanCode live.', spectator: true);
        replaceWith('/game');
      },
      onError: () {
        connecting = false;
        isSpectator = false;
        privateInviteCode = null;
        _setStatus(
            'Room code was not found, expired, or could not be reached.');
      },
    );
  }

  void _sendJoinPrivateRoom(String cleanCode, {required bool fromLink}) {
    final generation = _matchGeneration;
    _post(
      '/api/v1/rooms/private/join',
      {
        'playerId': playerId,
        'displayName': displayName,
        'code': cleanCode,
      },
      (j) async {
        pendingMatchMode = j['mode'] as String? ?? pendingMatchMode;
        if (!fromLink) {
          // Look up the actual mode before displaying rules or taking a seat.
          final accepted = await _confirmRules(pendingMatchMode);
          if (!_isCurrentSearch(generation)) return;
          if (!accepted) {
            cancelMatchmaking();
            navigatorKey.currentState?.pop();
            return;
          }
        }
        final socketUrl = j['socketUrl'] as String? ?? '';
        if (socketUrl.isEmpty) {
          connecting = false;
          _setStatus('Private room found, but socket was missing.');
          return;
        }
        _connectWs(
          socketUrl,
          readyStatus: 'Joined room $cleanCode. Waiting for players...',
        );
        replaceWith('/game');
      },
      onError: () {
        connecting = false;
        privateInviteCode = null;
        _setStatus(
            'Room code was not found, expired, or could not be reached.');
      },
    );
  }

  void _cancelPendingTicket() {
    final ticket = _matchmakingTicketId;
    _matchmakingTicketId = null;
    if (ticket != null) unawaited(_cancelServerTicket(ticket));
  }

  Future<void> _cancelServerTicket(String ticket) async {
    try {
      await _matchmakingClient
          .post(
            Uri.parse(
                '$_backendUrl/api/v1/matchmaking/tickets/${Uri.encodeComponent(ticket)}/cancel'),
            headers: _authorizedHeaders(),
          )
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      // Best effort: the server also expires abandoned tickets.
    }
  }

  void cancelMatchmaking() {
    _cancelPendingTicket();
    _matchGeneration++;
    privateInviteCode = null;
    _matchmakingTimer?.cancel();
    _matchmakingTimer = null;
    if (connecting) {
      _roomReadyTimer?.cancel();
      _wsSub?.cancel();
      _wsSub = null;
      _ws.disconnect();
      _clearActiveRoom();
      isSpectator = false;
      roomConnectionPhase = SocketConnectionPhase.idle;
      connecting = false;
      pendingMatchMode = 'classic_2p';
      _setStatus('Matchmaking cancelled.');
    }
  }

  void _openMatchmakingScreen() {
    clearTransientUi();
    navigatorKey.currentState?.pushNamed('/matchmaking');
  }

  void _scheduleLocalBotMatch(
    String mode, {
    required String reason,
    Duration delay = const Duration(milliseconds: 2500),
    String setupStatus = 'Setting up your game...',
  }) {
    final generation = _matchGeneration;
    _matchmakingTimer?.cancel();
    _matchmakingTimer = Timer(delay, () {
      _matchmakingTimer = null;
      if (!_isCurrentSearch(generation)) return;
      _setStatus(setupStatus);
      _startLocalBotMatch(mode, reason: reason);
      replaceWith('/game');
    });
  }

  void _pollTicket(String ticketId) {
    final generation = _matchGeneration;
    if (!_isCurrentSearch(generation)) return;
    // Poll quickly so a ticket that has just been paired is picked up without
    // making the player wait through a long refresh interval. If the live
    // queue stays empty, guarantee a playable local table after a short wait.
    final maxPollAttempts = _isSnakesLaddersMode(pendingMatchMode)
        ? _snakesMatchmakingPollAttempts
        : _ludoMatchmakingPollAttempts;
    if (_pollAttempts >= maxPollAttempts) {
      _fallbackToBots();
      return;
    }
    _matchmakingTimer?.cancel();
    _matchmakingTimer = Timer(_matchmakingPollInterval, () async {
      _matchmakingTimer = null;
      if (!_isCurrentSearch(generation)) return;
      try {
        final r = await _matchmakingClient
            .get(
              Uri.parse('$_backendUrl/api/v1/matchmaking/tickets/$ticketId'),
              headers: _authorizedHeaders(),
            )
            .timeout(const Duration(seconds: 6));
        if (!_isCurrentSearch(generation)) return;
        if (r.statusCode != 200) {
          _fallbackToBots();
          return;
        }
        final j = jsonDecode(r.body) as Map<String, dynamic>;
        final status = j['status'] as String? ?? 'waiting';
        if (status == 'matched') {
          final socketUrl = j['socketUrl'] as String? ?? '';
          if (socketUrl.isNotEmpty) {
            _connectWs(socketUrl);
            replaceWith('/game');
            return;
          }
        }
        if (status == 'waiting') {
          _pollAttempts++;
          _setStatus('Finding your table...');
          _pollTicket(ticketId);
        } else {
          _fallbackToBots();
        }
      } catch (_) {
        if (_isCurrentSearch(generation)) _fallbackToBots();
      }
    });
  }

  void _fallbackToBots() {
    if (_disposed || !connecting || fallbackBotStarted) return;
    fallbackBotStarted = true;
    currentMatchIsBot = true;
    _recordDiagnostic('matchmaking', 'Online search switched to local players');
    _cancelPendingTicket();
    _setStatus('Preparing your table...');
    _scheduleLocalBotMatch(
      pendingMatchMode,
      delay: const Duration(milliseconds: 900),
      reason: _isSnakesLaddersMode(pendingMatchMode)
          ? 'Snakes & Ladders ready. Tap the dice to move.'
          : 'Table ready. Roll when it is your turn.',
    );
  }

  void playNowWithBots() {
    if (!connecting || fallbackBotStarted) return;
    SoundService.tap();
    _fallbackToBots();
  }

  // ── WebSocket ──────────────────────────────────────────────────────────────

  void _connectWs(
    String socketPath, {
    String? readyStatus,
    bool spectator = false,
    bool reserved = false,
  }) {
    unawaited(voiceChat.leave());
    localMatchActive = false;
    _localBotTimer?.cancel();
    _localBotTimer = null;
    _ws.playerId = playerId;
    _ws.displayName = displayName;
    _ws.authToken = authToken;
    _ws.spectator = spectator;
    isSpectator = spectator;
    roomConnectionPhase = SocketConnectionPhase.connecting;
    _prefs.activeRoomSocketPath = socketPath;
    _prefs.activeRoomMode = pendingMatchMode;
    _prefs.activeRoomCode = privateInviteCode;
    _prefs.activeRoomSpectator = spectator;
    _wsSub?.cancel();
    _wsSub = _ws.messages.listen(_handleMessage);
    final generation = _matchGeneration;
    _wsConnectionSub?.cancel();
    _wsConnectionSub = _ws.connections.listen((connected) {
      if (_disposed ||
          localMatchActive ||
          generation != _matchGeneration ||
          lastSnapshot?.status == 'finished') return;
      if (!connected) {
        voiceChat.onSocketDisconnected();
        _setStatus('Reconnecting to your table...');
      } else {
        _setStatus(readyStatus ?? 'Connected. Waiting for the table...');
      }
    });
    _wsPhaseSub?.cancel();
    _wsPhaseSub = _ws.phases.listen((phase) {
      if (_disposed || generation != _matchGeneration) return;
      roomConnectionPhase = phase;
      _recordDiagnostic('socket', phase.name);
      notifyListeners();
    });
    _ws.connect(socketPath);
    _matchmakingTicketId = null;
    _roomReadyTimer?.cancel();
    _roomReadyTimer = Timer(const Duration(seconds: 30), () {
      if (!_isCurrentSearch(generation)) return;
      if (privateInviteCode != null && (mySeat != null || isSpectator)) return;
      _ws.disconnect();
      _wsSub?.cancel();
      _wsSub = null;
      if (reserved || privateInviteCode != null) {
        connecting = false;
        _clearActiveRoom();
        _setStatus(
            'The other players did not join. Return to the lobby to try again.');
        return;
      }
      _fallbackToBots();
    });
  }

  Future<void> _restoreActiveRoom() async {
    final socketPath = _prefs.activeRoomSocketPath;
    if (_disposed || socketPath == null || socketPath.isEmpty) return;
    if (lastSnapshot != null || connecting || authToken == null) return;
    pendingMatchMode = _prefs.activeRoomMode ?? pendingMatchMode;
    privateInviteCode = _prefs.activeRoomCode;
    isSpectator = _prefs.activeRoomSpectator;
    connecting = true;
    _recordDiagnostic(
        'restore', 'Restoring ${isSpectator ? 'spectator' : 'player'} room');
    _connectWs(
      socketPath,
      spectator: isSpectator,
      readyStatus:
          isSpectator ? 'Restoring live room...' : 'Rejoining your table...',
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed || !connecting) return;
      navigatorKey.currentState?.pushNamedAndRemoveUntil('/game', (_) => false);
    });
  }

  void _handleMessage(dynamic raw) {
    if (_disposed) return;
    try {
      final envelope = jsonDecode(raw.toString()) as Map<String, dynamic>;
      final type = envelope['type'] as String? ?? '';

      if (type == 'error') {
        if (envelope['code'] == 'voice_error') {
          voiceChat.reportError(
              envelope['message'] as String? ?? 'Voice is unavailable.');
          return;
        }
        _setStatus(envelope['message'] as String? ?? 'Room error');
        return;
      }

      if (type == 'reaction') {
        _rememberReaction(envelope);
        return;
      }

      if (type == 'voice_state') {
        unawaited(voiceChat.onVoiceState(
            (envelope['playerIds'] as List<dynamic>? ?? const [])
                .whereType<String>()));
        return;
      }

      if (type == 'voice_signal') {
        final from = envelope['fromPlayerId'] as String?;
        final signal = envelope['signal'] as Map<String, dynamic>?;
        if (from != null && signal != null)
          unawaited(voiceChat.onSignal(from, signal));
        return;
      }

      if (type == 'voice_peer_blocked') {
        final playerId = envelope['playerId'] as String?;
        if (playerId != null) unawaited(voiceChat.onPeerBlocked(playerId));
        return;
      }

      if (type == 'voice_report_received') {
        final playerId = envelope['targetPlayerId'] as String?;
        if (playerId != null) voiceChat.onReportReceived(playerId);
        return;
      }

      final snapRaw = envelope['snapshot'] as Map<String, dynamic>?;
      final eventStatus = _rememberRoomEvent(type, envelope, snapRaw);

      if (snapRaw != null) {
        final previousSnapshot = lastSnapshot;
        lastSnapshot = GameSnapshot.fromJson(snapRaw);
        if (type == 'move_accepted' &&
            previousSnapshot != null &&
            envelope['playerId'] == playerId) {
          _recordCapture(previousSnapshot, lastSnapshot!);
        }
        voiceChat.onRoomSnapshot(
            lastSnapshot!.roomId, lastSnapshot!.status == 'playing');
        pendingMatchMode = lastSnapshot!.mode;
        if ((lastSnapshot!.status == 'playing' && mySeat != null) ||
            isSpectator) {
          connecting = false;
          _roomReadyTimer?.cancel();
          _roomReadyTimer = null;
        }

        if (previousSnapshot != null &&
            lastSnapshot!.status == 'playing' &&
            previousSnapshot.currentTurnSeat != lastSnapshot!.currentTurnSeat &&
            lastSnapshot!.currentTurnSeat == mySeat) {
          SoundService.turn();
        }

        // Track roll event
        if (type == 'dice_rolled') {
          lastRollValue = envelope['value'] as int? ?? 0;
          lastRollPlayerId = envelope['playerId'] as String?;
          lastRollSequence++;
        }

        if (type == 'move_accepted' &&
            lastSnapshot!.mode == snakesLaddersMode &&
            previousSnapshot != null) {
          final pieceId = envelope['pieceId'] as String? ?? '';
          final before = previousSnapshot.pieces
              .where((piece) => piece.pieceId == pieceId)
              .firstOrNull;
          final after = lastSnapshot!.pieces
              .where((piece) => piece.pieceId == pieceId)
              .firstOrNull;
          if (before != null && after != null) {
            final rolledLanding = before.progress + lastRollValue;
            if (after.progress > rolledLanding) {
              SoundService.ladder();
            } else if (after.progress < rolledLanding) {
              SoundService.snake();
            }
          }
        }

        notifyListeners();

        if (eventStatus != null && eventStatus.isNotEmpty) {
          _setStatus(eventStatus);
        }

        _scheduleAutomaticTurnAction();

        if (lastSnapshot!.status == 'finished') {
          _clearActiveRoom();
          if (!isSpectator) {
            _trackMatchResult(lastSnapshot!);
            _scheduleResults(const Duration(milliseconds: 1500));
          }
        }
      } else if (eventStatus != null && eventStatus.isNotEmpty) {
        _setStatus(eventStatus);
      }
    } catch (error) {
      _recordDiagnostic('message', 'Invalid room message: $error');
    }
  }

  String? _rememberRoomEvent(
      String type, Map<String, dynamic> e, Map<String, dynamic>? snap) {
    if (type == 'dice_rolled') {
      final val = e['value'] as int? ?? 0;
      final pid = e['playerId'] as String? ?? '';
      final mine = playerId == pid;
      final moves = snap?['availableMoves'] as List<dynamic>?;
      final hasMoves = moves != null && moves.isNotEmpty;
      if (mine) {
        return hasMoves
            ? (snap?['mode'] == snakesLaddersMode
                ? 'You rolled $val. Moving your token...'
                : 'You rolled $val. Tap a highlighted piece.')
            : 'You rolled $val. No legal move, turn passed.';
      }
      return '${_playerName(snap, pid)} rolled $val.';
    }

    if (type == 'turn_skipped') {
      final pid = e['playerId'] as String? ?? '';
      final mine = playerId == pid;
      final reason = e['reason'] as String? ?? '';
      if (reason == 'turn_timeout') {
        return mine
            ? 'You ran out of time. Turn passed.'
            : '${_playerName(snap, pid)} ran out of time.';
      }
      final roll = (lastRollValue > 0 && pid == lastRollPlayerId)
          ? ' rolled $lastRollValue'
          : '';
      return mine
          ? 'You$roll. No legal move, turn passed.'
          : '${_playerName(snap, pid)}$roll and had no legal move.';
    }

    if (type == 'move_accepted') {
      final pid = e['playerId'] as String? ?? '';
      final mine = playerId == pid;
      final piece = e['pieceId'] as String? ?? '';
      final captures = e['capturedPieceIds'] as List<dynamic>? ?? const [];
      if (captures.isNotEmpty) {
        return mine
            ? 'Capture! You get a free turn.'
            : '${_playerName(snap, pid)} captured a piece and gets a free turn.';
      }
      return mine
          ? 'Moved $piece.'
          : '${_playerName(snap, pid)} moved a piece.';
    }

    if (type == 'match_finished') {
      if (snap?['mode'] == teamLudoMode && snap != null) {
        return GameSnapshot.fromJson(snap).didWin(playerId)
            ? 'Your team won!'
            : 'The other team won.';
      }
      final winner = e['winnerPlayerId'] as String? ?? '';
      if (winner.isEmpty && snap?['mode'] == quickLudoMode) return 'Draw!';
      return playerId == winner
          ? 'You won the match.'
          : '${_playerName(snap, winner)} won the match.';
    }

    return null;
  }

  void _rememberReaction(Map<String, dynamic> e) {
    final text = (e['text'] as String? ?? '').trim();
    if (text.isEmpty) return;
    lastReactionText = text;
    lastReactionIsEmoji = e['isEmoji'] != false;
    lastReactionPlayerId = e['playerId'] as String?;
    reactionSequence++;
    notifyListeners();
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  // Local bot table used when the online backend is unavailable.

  void _startLocalBotMatch(String mode, {required String reason}) {
    _ws.disconnect();
    _localBotTimer?.cancel();
    _localBotTimer = null;
    _autoRollTimer?.cancel();
    _autoRollTimer = null;

    if (playerId == null || playerId!.isEmpty) {
      playerId = 'local_${DateTime.now().millisecondsSinceEpoch}';
      _prefs.playerId = playerId;
    }

    final snakeMode = _isSnakesLaddersMode(mode);
    final isQuick = mode == quickLudoMode;
    final maxPlayers = snakeMode ? 4 : _playersForMode(mode);
    final seats = List<SeatState>.generate(maxPlayers, (seat) {
      if (seat == 0) {
        return SeatState(
          seat: seat,
          playerId: playerId!,
          displayName: displayName,
          isBot: false,
        );
      }
      return SeatState(
        seat: seat,
        playerId: 'local_bot_$seat',
        displayName: _cupOpponent ?? (maxPlayers == 2 ? 'Bot' : 'Bot $seat'),
        isBot: true,
      );
    });

    final pieces = snakeMode
        ? <PieceState>[
            for (final seat in seats)
              PieceState(
                pieceId: 's${seat.seat}_snake',
                seat: seat.seat,
                state: 'track',
                progress: 1,
                trackIndex: 1,
              ),
          ]
        : <PieceState>[
            for (final seat in seats)
              for (int i = 0; i < (isQuick ? 2 : 4); i++)
                PieceState(
                  pieceId: 's${seat.seat}_p$i',
                  seat: seat.seat,
                  state: 'yard',
                  progress: _yardProgress,
                  trackIndex: -1,
                ),
          ];

    _ws.playerId = playerId;
    _ws.displayName = displayName;
    currentMatchIsBot = true;
    localMatchActive = true;
    fallbackBotStarted = true;
    connecting = false;
    lastRollValue = 0;
    lastRollPlayerId = null;
    lastRollSequence = 0;
    _matchResultTracked = false;
    final now = DateTime.now().millisecondsSinceEpoch;
    lastSnapshot = GameSnapshot(
      roomId:
          'local_${DateTime.now().millisecondsSinceEpoch}_$_matchGeneration',
      seats: seats,
      pieces: pieces,
      diceValue: 0,
      currentTurnSeat: 0,
      status: 'playing',
      availableMoves: const [],
      winnerPlayerId: '',
      mode: mode,
      turnStartedAt: now,
      turnDeadlineAt: now +
          (isQuick ? GameSnapshot.quickTurnDuration.inMilliseconds : 30000),
      matchDeadlineAt:
          isQuick ? now + GameSnapshot.quickDuration.inMilliseconds : 0,
      updatedAt: now,
    );
    _quickMatchTimer?.cancel();
    if (isQuick) {
      _quickMatchTimer = Timer(GameSnapshot.quickDuration, _finishQuickMatch);
    }
    _setStatus(reason);
    _scheduleLocalBots();
  }

  bool _quickClockExpired() {
    final snap = lastSnapshot;
    if (!localMatchActive ||
        snap == null ||
        !snap.isQuick ||
        snap.status != 'playing' ||
        snap.matchDeadlineAt <= 0 ||
        DateTime.now().millisecondsSinceEpoch < snap.matchDeadlineAt) {
      return false;
    }
    _finishQuickMatch();
    return true;
  }

  void _finishQuickMatch() {
    final snap = lastSnapshot;
    if (!localMatchActive ||
        snap == null ||
        !snap.isQuick ||
        snap.status != 'playing') return;
    final finished = _copySnapshot(snap,
        status: 'finished',
        winnerPlayerId: snap.quickClockWinner(),
        diceValue: 0,
        availableMoves: const []);
    lastSnapshot = finished;
    _setStatus(finished.isDraw
        ? 'Time is up. It’s a draw.'
        : finished.didWin(playerId)
            ? 'Time is up. You won!'
            : 'Time is up. Bot won.');
    _trackMatchResult(finished);
    _scheduleResults(const Duration(milliseconds: 1200));
  }

  void _rollLocalDice() {
    if (_quickClockExpired()) return;
    _autoRollTimer?.cancel();
    _autoRollTimer = null;
    if (!_canAct()) return;
    if (!_isMyTurn()) {
      _setStatus('Wait for your turn.');
      return;
    }
    if (_hasDiceValue()) {
      _setStatus('Move a highlighted piece first.');
      return;
    }

    final snap = lastSnapshot!;
    if (_isSnakesLaddersMode(snap.mode)) {
      _rollSnakesLaddersDice(snap);
      return;
    }

    final seat = mySeat ?? snap.currentTurnSeat;
    final value = _nextLocalDice(snap, seat);
    final moves = _localLegalMoves(snap, seat, value);

    SoundService.roll();
    lastRollValue = value;
    lastRollPlayerId = playerId;
    lastRollSequence++;

    if (moves.isEmpty) {
      lastSnapshot = _advanceLocalTurn(snap);
      _setStatus('You rolled $value. No legal move, turn passed.');
      _scheduleLocalBots();
      return;
    }

    lastSnapshot = _copySnapshot(
      snap,
      diceValue: value,
      availableMoves: moves,
    );
    _setStatus('You rolled $value. Tap a highlighted piece.');
    if (autoRollEnabled && moves.length == 1) {
      _scheduleAutoMove(moves.single);
    }
  }

  void expireLocalTurnIfNeeded() {
    if (_quickClockExpired()) return;
    final snap = lastSnapshot;
    if (!localMatchActive ||
        snap == null ||
        snap.status != 'playing' ||
        snap.turnDeadlineAt <= 0 ||
        DateTime.now().millisecondsSinceEpoch < snap.turnDeadlineAt) {
      return;
    }
    final seat = _currentLocalSeat(snap);
    if (seat == null || seat.isBot) return;
    lastSnapshot = _advanceLocalTurn(snap);
    SoundService.warning();
    _setStatus('Time is up. ${_currentTurnLabel(lastSnapshot!)} is next.');
    _scheduleLocalBots();
  }

  void _rollSnakesLaddersDice(GameSnapshot snap) {
    final seat = mySeat ?? snap.currentTurnSeat;
    final value = _rng.nextInt(6) + 1;
    final moves = _snakesLaddersLegalMoves(snap, seat, value);

    SoundService.roll();
    lastRollValue = value;
    lastRollPlayerId = playerId;
    lastRollSequence++;

    if (moves.isEmpty) {
      lastSnapshot = _advanceLocalTurn(snap);
      _setStatus('You rolled $value. Need exact roll to reach 100.');
      _scheduleLocalBots();
      return;
    }

    lastSnapshot = _copySnapshot(
      snap,
      diceValue: value,
      availableMoves: moves,
    );
    _setStatus('You rolled $value. Moving your token...');
    _scheduleAutoMove(moves.single);
  }

  void _moveLocalPiece(String pieceId) {
    if (_quickClockExpired()) return;
    _autoMoveTimer?.cancel();
    _autoMoveTimer = null;
    _autoRollTimer?.cancel();
    _autoRollTimer = null;
    if (!_canAct()) return;
    if (!_isMyTurn()) {
      _setStatus('Wait for your turn.');
      return;
    }
    if (!_hasDiceValue()) {
      _setStatus('Roll before moving a piece.');
      return;
    }

    final moves = lastSnapshot?.availableMoves ?? [];
    if (!moves.contains(pieceId)) {
      _setStatus('That piece cannot move.');
      return;
    }

    final before = lastSnapshot!;
    SoundService.move();
    final after = _isSnakesLaddersMode(before.mode)
        ? _applySnakesLaddersMove(before, pieceId)
        : _applyLocalMove(before, pieceId);
    lastSnapshot = after;
    _recordCapture(before, after);

    if (after.status == 'finished') {
      _setStatus(
        _isSnakesLaddersMode(after.mode)
            ? 'You reached 100 and won.'
            : after.isTeam
                ? 'Your team won!'
                : 'You won the match.',
      );
      _trackMatchResult(after);
      _scheduleResults(const Duration(milliseconds: 1200));
      return;
    }

    final sameTurn = after.currentTurnSeat == (mySeat ?? -1);
    final captured = _didSeatCapture(before, after, mySeat ?? -1);
    if (_isSnakesLaddersMode(after.mode)) {
      _setStatus('You moved. ${_currentTurnLabel(after)} is next.');
      _scheduleLocalBots();
      return;
    }
    _setStatus(
      captured
          ? 'Capture! You get a free turn.'
          : sameTurn
              ? 'You moved a piece. Bonus roll.'
              : 'You moved a piece. ${_currentTurnLabel(after)} is next.',
    );
    _scheduleLocalBots();
  }

  void _scheduleLocalBots(
      {Duration delay = const Duration(milliseconds: 650)}) {
    _localBotTimer?.cancel();
    _localBotTimer = null;
    if (!localMatchActive) return;
    final snap = lastSnapshot;
    if (snap == null || snap.status != 'playing') return;
    final seat = _currentLocalSeat(snap);
    if (seat == null) return;
    if (!seat.isBot) {
      _scheduleAutoRoll(delay: delay);
      return;
    }

    _localBotTimer = Timer(delay, _playLocalBotTurn);
  }

  void _scheduleAutoRoll({
    Duration delay = const Duration(milliseconds: 520),
  }) {
    _autoRollTimer?.cancel();
    _autoRollTimer = null;
    if (!_canAutoRollNow) return;
    _autoRollTimer = Timer(delay, () {
      _autoRollTimer = null;
      if (_canAutoRollNow) rollDice();
    });
  }

  void _scheduleAutoMove(
    String pieceId, {
    Duration delay = const Duration(milliseconds: 760),
  }) {
    _autoMoveTimer?.cancel();
    _autoMoveTimer = null;
    final before = lastSnapshot;
    final snakes = before?.mode == snakesLaddersMode;
    if (!autoRollEnabled && !snakes) return;
    final generation = _matchGeneration;
    _autoMoveTimer = Timer(delay, () {
      _autoMoveTimer = null;
      final snap = lastSnapshot;
      if (_disposed ||
          generation != _matchGeneration ||
          (!autoRollEnabled && !snakes) ||
          snap == null ||
          snap.status != 'playing' ||
          snap.diceValue != before?.diceValue ||
          snap.availableMoves.length != 1 ||
          !snap.availableMoves.contains(pieceId) ||
          !_isMyTurn()) return;
      movePiece(pieceId);
    });
  }

  bool get _canAutoRollNow {
    if (!autoRollEnabled) return false;
    final snap = lastSnapshot;
    final seat = mySeat;
    return snap != null &&
        seat != null &&
        snap.status == 'playing' &&
        snap.currentTurnSeat == seat &&
        snap.diceValue == 0 &&
        (localMatchActive || _ws.isConnected);
  }

  void _scheduleAutomaticTurnAction() {
    if (!autoRollEnabled && lastSnapshot?.mode != snakesLaddersMode) return;
    final snap = lastSnapshot;
    if (snap == null || !_isMyTurn()) return;
    if (snap.diceValue > 0) {
      if (snap.availableMoves.length == 1) {
        _scheduleAutoMove(snap.availableMoves.single);
      }
      return;
    }
    _scheduleAutoRoll();
  }

  void _playLocalBotTurn() {
    if (!localMatchActive || _quickClockExpired()) return;
    final snap = lastSnapshot;
    if (snap == null || snap.status != 'playing') return;
    if (_isSnakesLaddersMode(snap.mode)) {
      _playSnakesLaddersBotTurn(snap);
      return;
    }
    final seat = _currentLocalSeat(snap);
    if (seat == null || !seat.isBot) return;

    final value = _nextLocalDice(snap, seat.seat);
    final moves = _localLegalMoves(snap, seat.seat, value);
    final name = publicSeatName(seat);

    SoundService.roll();
    lastRollValue = value;
    lastRollPlayerId = seat.playerId;
    lastRollSequence++;

    if (moves.isEmpty) {
      lastSnapshot = _advanceLocalTurn(snap);
      _setStatus('$name rolled $value and had no legal move.');
      _scheduleLocalBots();
      return;
    }

    lastSnapshot = _copySnapshot(
      snap,
      diceValue: value,
      availableMoves: moves,
    );
    _setStatus('$name rolled $value.');

    _localBotTimer = Timer(Duration(milliseconds: 750 + _rng.nextInt(450)), () {
      if (!localMatchActive || _quickClockExpired()) return;
      final current = lastSnapshot;
      if (current == null ||
          current.status != 'playing' ||
          current.currentTurnSeat != seat.seat ||
          current.diceValue != value) {
        return;
      }

      final move = _chooseLocalBotMove(current, moves);
      SoundService.move();
      final after = _applyLocalMove(current, move);
      lastSnapshot = after;

      if (after.status == 'finished') {
        _setStatus(after.isTeam
            ? (after.didWin(playerId)
                ? 'Your team won!'
                : 'The other team won.')
            : '$name won the match.');
        _trackMatchResult(after);
        _scheduleResults(const Duration(milliseconds: 1200));
        return;
      }

      final sameTurn = after.currentTurnSeat == seat.seat;
      final captured = _didSeatCapture(current, after, seat.seat);
      _setStatus(
        captured
            ? '$name captured a piece and gets a free turn.'
            : sameTurn
                ? '$name moved a piece. Bonus roll.'
                : '$name moved a piece. ${_currentTurnLabel(after)} is next.',
      );
      _scheduleLocalBots();
    });
  }

  void _playSnakesLaddersBotTurn(GameSnapshot snap) {
    final seat = _currentLocalSeat(snap);
    if (seat == null || !seat.isBot) return;

    final value = _rng.nextInt(6) + 1;
    final moves = _snakesLaddersLegalMoves(snap, seat.seat, value);
    final name = publicSeatName(seat);

    SoundService.roll();
    lastRollValue = value;
    lastRollPlayerId = seat.playerId;
    lastRollSequence++;

    if (moves.isEmpty) {
      lastSnapshot = _advanceLocalTurn(snap);
      _setStatus('$name rolled $value and needs exact roll for 100.');
      _scheduleLocalBots();
      return;
    }

    lastSnapshot = _copySnapshot(
      snap,
      diceValue: value,
      availableMoves: moves,
    );
    _setStatus('$name rolled $value.');

    _localBotTimer = Timer(Duration(milliseconds: 750 + _rng.nextInt(450)), () {
      if (!localMatchActive) return;
      final current = lastSnapshot;
      if (current == null ||
          current.status != 'playing' ||
          current.currentTurnSeat != seat.seat ||
          current.diceValue != value) {
        return;
      }

      final move = moves.first;
      SoundService.move();
      final after = _applySnakesLaddersMove(current, move);
      lastSnapshot = after;

      if (after.status == 'finished') {
        _setStatus('$name reached 100 and won.');
        _trackMatchResult(after);
        _scheduleResults(const Duration(milliseconds: 1200));
        return;
      }

      _setStatus('$name moved. ${_currentTurnLabel(after)} is next.');
      _scheduleLocalBots();
    });
  }

  GameSnapshot _applySnakesLaddersMove(GameSnapshot snap, String pieceId) {
    final dice = snap.diceValue;
    final movingPiece = snap.pieces.firstWhere((p) => p.pieceId == pieceId);
    final moverSeat = movingPiece.seat;
    final rolledProgress = movingPiece.progress + dice;
    final nextProgress = _snakeLadders[rolledProgress] ??
        _snakeDrops[rolledProgress] ??
        rolledProgress;
    if (nextProgress > rolledProgress) {
      SoundService.ladder();
    } else if (nextProgress < rolledProgress) {
      SoundService.snake();
    }
    final nextState =
        nextProgress >= _snakeFinishProgress ? 'finished' : 'track';

    final pieces = snap.pieces.map((piece) {
      if (piece.pieceId != pieceId) return piece;
      return PieceState(
        pieceId: piece.pieceId,
        seat: piece.seat,
        state: nextState,
        progress: nextProgress,
        trackIndex: nextProgress,
      );
    }).toList();

    final winner = nextProgress >= _snakeFinishProgress
        ? snap.seats.firstWhere((seat) => seat.seat == moverSeat).playerId
        : '';
    if (winner.isNotEmpty) {
      return _copySnapshot(
        snap,
        pieces: pieces,
        diceValue: 0,
        availableMoves: const [],
        winnerPlayerId: winner,
        status: 'finished',
      );
    }

    return _advanceLocalTurn(
      _copySnapshot(
        snap,
        pieces: pieces,
        diceValue: 0,
        availableMoves: const [],
      ),
    );
  }

  // Used by gameplay and the bot's lookahead. Keep simulations free of
  // side effects such as sound, analytics, achievement awards or RNG calls.
  GameSnapshot _applyLocalMove(GameSnapshot snap, String pieceId) {
    final dice = snap.diceValue;
    final movingPiece = snap.pieces.firstWhere((p) => p.pieceId == pieceId);
    final moverSeat = movingPiece.seat;
    final nextProgress =
        movingPiece.progress == _yardProgress ? 0 : movingPiece.progress + dice;
    final nextTrack = _trackIndexFor(moverSeat, nextProgress, snap.mode);
    final nextState = _stateForProgress(nextProgress, snap.mode);
    final capturedOpponent = nextTrack != null &&
        !_safeTrackIndexesForMode(snap.mode).contains(nextTrack) &&
        snap.pieces.any((piece) =>
            !snap.sameSide(piece.seat, moverSeat) &&
            piece.trackIndex == nextTrack &&
            piece.state == 'track');

    var pieces = snap.pieces.map((piece) {
      if (piece.pieceId != pieceId) return piece;
      return PieceState(
        pieceId: piece.pieceId,
        seat: piece.seat,
        state: nextState,
        progress: nextProgress,
        trackIndex: nextTrack ?? -1,
      );
    }).toList();

    if (nextTrack != null &&
        !_safeTrackIndexesForMode(snap.mode).contains(nextTrack)) {
      pieces = pieces.map((piece) {
        if (snap.sameSide(piece.seat, moverSeat) ||
            piece.trackIndex != nextTrack ||
            piece.state != 'track') {
          return piece;
        }
        return PieceState(
          pieceId: piece.pieceId,
          seat: piece.seat,
          state: 'yard',
          progress: _yardProgress,
          trackIndex: -1,
        );
      }).toList();
    }

    final won = _seatFinished(pieces, moverSeat) &&
        (!snap.isTeam || _seatFinished(pieces, (moverSeat + 2) % 4));
    final winner = won
        ? snap.seats
            .firstWhere((seat) => seat.seat == snap.currentTurnSeat)
            .playerId
        : '';
    if (winner.isNotEmpty) {
      return _copySnapshot(
        snap,
        pieces: pieces,
        diceValue: 0,
        availableMoves: const [],
        winnerPlayerId: winner,
        status: 'finished',
      );
    }

    final moved = _copySnapshot(
      snap,
      pieces: pieces,
      diceValue: 0,
      availableMoves: const [],
    );
    if (dice != 6 && !capturedOpponent) return _advanceLocalTurn(moved);
    final now = DateTime.now().millisecondsSinceEpoch;
    return _copySnapshot(moved,
        turnStartedAt: now, turnDeadlineAt: _nextLocalDeadline(snap, now));
  }

  bool _didSeatCapture(
    GameSnapshot before,
    GameSnapshot after,
    int moverSeat,
  ) {
    if (moverSeat < 0) return false;
    final afterById = {for (final piece in after.pieces) piece.pieceId: piece};
    return before.pieces.any((piece) {
      if (before.sameSide(piece.seat, moverSeat) || piece.state != 'track')
        return false;
      final updated = afterById[piece.pieceId];
      return updated != null &&
          updated.state == 'yard' &&
          updated.progress == _yardProgress;
    });
  }

  List<String> _localLegalMoves(GameSnapshot snap, int seat, int diceValue) {
    if (_isSnakesLaddersMode(snap.mode)) {
      return _snakesLaddersLegalMoves(snap, seat, diceValue);
    }
    final movingSeat = snap.movingSeat(seat);
    return snap.pieces
        .where((piece) => piece.seat == movingSeat)
        .where((piece) => _canLocalPieceMove(piece, diceValue, snap.mode))
        .map((piece) => piece.pieceId)
        .toList();
  }

  List<String> _snakesLaddersLegalMoves(
      GameSnapshot snap, int seat, int diceValue) {
    return snap.pieces
        .where((piece) => piece.seat == seat)
        .where((piece) =>
            piece.state != 'finished' &&
            piece.progress + diceValue <= _snakeFinishProgress)
        .map((piece) => piece.pieceId)
        .toList();
  }

  bool _canLocalPieceMove(PieceState piece, int diceValue, String mode) {
    if (piece.state == 'finished') return false;
    if (piece.progress == _yardProgress) return diceValue == 6;
    return piece.progress + diceValue <= _finishProgressForMode(mode);
  }

  int _nextLocalDeadline(GameSnapshot snap, int now) => snap.isQuick
      ? math.min(snap.matchDeadlineAt,
          now + GameSnapshot.quickTurnDuration.inMilliseconds)
      : now + 30000;

  GameSnapshot _advanceLocalTurn(GameSnapshot snap) {
    final activeSeats = snap.seats
        .where((seat) => snap.isTeam || !_seatFinished(snap.pieces, seat.seat))
        .map((seat) => seat.seat)
        .toList()
      ..sort();
    if (activeSeats.isEmpty) return snap;

    final index = activeSeats.indexOf(snap.currentTurnSeat);
    final nextIndex = index < 0 ? 0 : (index + 1) % activeSeats.length;
    final now = DateTime.now().millisecondsSinceEpoch;
    return _copySnapshot(
      snap,
      currentTurnSeat: activeSeats[nextIndex],
      diceValue: 0,
      availableMoves: const [],
      turnStartedAt: now,
      turnDeadlineAt: _nextLocalDeadline(snap, now),
      updatedAt: now,
    );
  }

  String _chooseLocalBotMove(GameSnapshot snap, List<String> moves) {
    if (moves.length == 1) return moves.first;
    // Difficulty changes token selection only. Everyone rolls the same die.
    if (activeDifficulty == 'easy') return moves[_rng.nextInt(moves.length)];
    int score(String id) => activeDifficulty == 'extreme'
        ? _extremeScore(snap, id)
        : _scoreLocalMove(snap, id, strategic: activeDifficulty == 'hard');
    var best = moves.first;
    var bestScore = score(best);
    for (final id in moves.skip(1)) {
      final candidate = score(id);
      if (candidate > bestScore) {
        best = id;
        bestScore = candidate;
      }
    }
    return best;
  }

  // Score the best legal reply to each of the six possible rolls, including
  // our own follow-up when a capture or six wins another turn.
  int _extremeScore(GameSnapshot snap, String id) {
    final after = _applyLocalMove(snap, id);
    if (after.status == 'finished') return 1000000;
    final next = after.currentTurnSeat;
    // Count the actual progress a capture takes away, including stacks.
    int lostSteps(GameSnapshot before, GameSnapshot result) {
      var steps = 0;
      for (var i = 0; i < before.pieces.length; i++) {
        if (result.pieces[i].state == 'yard' &&
            before.pieces[i].state == 'track') {
          steps += before.pieces[i].progress + 1;
        }
      }
      return steps;
    }

    var score = (_scoreLocalMove(snap, id) + 3 * lostSteps(snap, after)) * 6;
    final ownReply = snap.sameSide(next, snap.currentTurnSeat);
    for (var die = 1; die <= 6; die++) {
      final reply = _copySnapshot(after, diceValue: die);
      var bestReply = 0;
      for (final move in _localLegalMoves(reply, next, die)) {
        final result = _applyLocalMove(reply, move);
        final value = result.status == 'finished'
            ? 6000
            : _scoreLocalMove(reply, move, strategic: false) +
                3 * lostSteps(reply, result);
        bestReply = math.max(bestReply, value);
      }
      score += ownReply ? bestReply : -bestReply;
    }
    return score;
  }

  int _scoreLocalMove(GameSnapshot snap, String pieceId,
      {bool strategic = true}) {
    final piece = snap.pieces.where((p) => p.pieceId == pieceId).firstOrNull;
    if (piece == null) return 0;
    if (_isSnakesLaddersMode(snap.mode)) {
      final rolled = piece.progress + snap.diceValue;
      final landed = _snakeLadders[rolled] ?? _snakeDrops[rolled] ?? rolled;
      return landed + (_snakeLadders.containsKey(rolled) ? 60 : 0);
    }
    final nextProgress =
        piece.progress == _yardProgress ? 0 : piece.progress + snap.diceValue;
    final nextTrack = _trackIndexFor(piece.seat, nextProgress, snap.mode);
    final captures = nextTrack != null &&
        !_safeTrackIndexesForMode(snap.mode).contains(nextTrack) &&
        snap.pieces.any((other) =>
            !snap.sameSide(other.seat, piece.seat) &&
            other.trackIndex == nextTrack &&
            other.state == 'track');
    final score =
        (nextProgress == _finishProgressForMode(snap.mode) ? 250 : 0) +
            (captures ? 180 : 0) +
            (piece.progress == _yardProgress ? 45 : 0) +
            nextProgress;
    if (!strategic) return score;

    final safe = _safeTrackIndexesForMode(snap.mode);
    final length = _trackLengthForMode(snap.mode);
    bool exposed(int? track) {
      if (track == null || track < 0 || safe.contains(track)) return false;
      return snap.pieces.any((other) {
        if (snap.sameSide(other.seat, piece.seat) || other.state != 'track')
          return false;
        final distance = (track - other.trackIndex) % length;
        // A token entering its private home lane cannot capture on the loop.
        return distance >= 1 &&
            distance <= 6 &&
            other.progress + distance < length;
      });
    }

    final futureDanger = exposed(nextTrack);
    return score +
        (exposed(piece.trackIndex) && !futureDanger ? 60 : 0) +
        (safe.contains(nextTrack) ? 22 : 0) -
        (futureDanger ? 55 : 0);
  }

  int _nextLocalDice(GameSnapshot snap, int seat) => _rng.nextInt(6) + 1;

  Future<bool> _confirmRules(String mode,
      {bool offline = false,
      bool cup = false,
      ValueChanged<bool>? onOnline}) async {
    if (_rulesOpen) return false;
    final context = navigatorKey.currentContext;
    if (context == null) return true;
    _rulesOpen = true;
    try {
      // Snakes & Ladders moves the only token automatically after each roll.
      if (!gameTutorialSeen && !_isSnakesLaddersMode(mode)) {
        await showPlayLesson(context);
        if (_disposed || !context.mounted) return false;
        markGameTutorialSeen();
      }
      final chooseDifficulty = offline && !_isSnakesLaddersMode(mode);
      var selected = _normalizeDifficulty(matchDifficulty);
      var online = false;
      Widget difficulty() => BotDifficultyPicker(
          initialDifficulty: selected, onChanged: (value) => selected = value);
      final accepted = await showMatchRules(
        context,
        mode,
        matchOptions: cup
            ? Text('Season cup  •  ${season.opponent}  •  ${season.cupLevel}',
                style: const TextStyle(fontWeight: FontWeight.bold))
            : onOnline != null
                ? MatchConnectionPicker(
                    bots: difficulty(),
                    onOnline: (value) => online = value,
                  )
                : chooseDifficulty
                    ? difficulty()
                    : null,
      );
      if (accepted) onOnline?.call(online);
      if (accepted && chooseDifficulty && !online && !_disposed) {
        setMatchDifficulty(selected);
      }
      return accepted;
    } finally {
      _rulesOpen = false;
    }
  }

  String _currentTurnLabel(GameSnapshot snap) {
    final seat = _currentLocalSeat(snap);
    if (seat == null) return 'Next player';
    if (seat.playerId == playerId) return 'Your turn';
    return publicSeatName(seat);
  }

  int? _trackIndexFor(int seat, int progress, String mode) {
    if (_isSnakesLaddersMode(mode)) {
      if (progress < 1 || progress > _snakeFinishProgress) return null;
      return progress;
    }
    final trackLength = _trackLengthForMode(mode);
    final starts = _startOffsetsForMode(mode);
    if (progress < 0 || progress >= trackLength) return null;
    return (starts[seat.clamp(0, starts.length - 1)] + progress) % trackLength;
  }

  String _stateForProgress(int progress, String mode) {
    if (_isSnakesLaddersMode(mode)) {
      return progress >= _snakeFinishProgress ? 'finished' : 'track';
    }
    if (progress == _yardProgress) return 'yard';
    if (progress >= _finishProgressForMode(mode)) return 'finished';
    if (progress >= _trackLengthForMode(mode)) return 'home';
    return 'track';
  }

  int _playersForMode(String mode) {
    final clean = mode.toLowerCase();
    if (_isSnakesLaddersMode(mode)) return 4;
    if (clean.contains('4p') || clean.contains('4_player')) return 4;
    if (clean.contains('3p') || clean.contains('3_player')) return 3;
    return 2;
  }

  bool _isSnakesLaddersMode(String mode) =>
      mode.toLowerCase() == snakesLaddersMode;

  int _trackLengthForMode(String mode) =>
      _isSnakesLaddersMode(mode) ? _snakeFinishProgress : _classicTrackLength;

  int _finishProgressForMode(String mode) => _isSnakesLaddersMode(mode)
      ? _snakeFinishProgress
      : _classicFinishProgress;

  List<int> _startOffsetsForMode(String mode) => _localStartOffsets;

  Set<int> _safeTrackIndexesForMode(String mode) => _localSafeTrackIndexes;

  bool _seatFinished(List<PieceState> pieces, int seat) {
    final seatPieces = pieces.where((piece) => piece.seat == seat).toList();
    return seatPieces.isNotEmpty &&
        seatPieces.every((piece) => piece.state == 'finished');
  }

  SeatState? _currentLocalSeat(GameSnapshot snap) {
    return snap.seats
        .where((seat) => seat.seat == snap.currentTurnSeat)
        .firstOrNull;
  }

  GameSnapshot _copySnapshot(
    GameSnapshot snap, {
    List<SeatState>? seats,
    List<PieceState>? pieces,
    int? diceValue,
    int? currentTurnSeat,
    String? status,
    List<String>? availableMoves,
    String? winnerPlayerId,
    String? mode,
    int? turnStartedAt,
    int? turnDeadlineAt,
    int? updatedAt,
  }) {
    return GameSnapshot(
      roomId: snap.roomId,
      seats: seats ?? snap.seats,
      pieces: pieces ?? snap.pieces,
      diceValue: diceValue ?? snap.diceValue,
      currentTurnSeat: currentTurnSeat ?? snap.currentTurnSeat,
      status: status ?? snap.status,
      availableMoves: availableMoves ?? snap.availableMoves,
      winnerPlayerId: winnerPlayerId ?? snap.winnerPlayerId,
      mode: mode ?? snap.mode,
      turnStartedAt: turnStartedAt ?? snap.turnStartedAt,
      turnDeadlineAt: turnDeadlineAt ?? snap.turnDeadlineAt,
      matchDeadlineAt: snap.matchDeadlineAt,
      updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
    );
  }

  void _ensurePlayerIdentity() {
    if (playerId != null && playerId!.isNotEmpty) return;
    playerId = 'local_${DateTime.now().millisecondsSinceEpoch}';
    authToken = null;
    _prefs.playerId = playerId;
    _prefs.authToken = null;
    _ws.playerId = playerId;
    _ws.displayName = displayName;
    _ws.authToken = null;
  }

  void _applyPlayer(Map<String, dynamic> player, {bool restoring = false}) {
    final id = player['id'] as String? ?? playerId;
    final name = player['displayName'] as String?;
    if (restoring && id != playerId) {
      // A different App Store account must not inherit the previous name.
      _displayNameChosen = name != null &&
          name.trim().isNotEmpty &&
          name != PrefsService.guestName &&
          (_readInt(player['age'], fallback: 0) > 0 ||
              (player['countryCode'] ?? 'US') != 'US');
      _prefs.displayNameChosen = _displayNameChosen;
      displayName = name ?? PrefsService.guestName;
    } else if (isGuest && name != null) {
      // A late guest response must not replace a name just entered on sign-up.
      displayName = name;
    }
    if (!restoring &&
        id != null &&
        playerId?.startsWith('local_') == true &&
        _prefs.readProgress('$_backendUrl|$id') == '{}') {
      _prefs.saveProgress('$_backendUrl|$id', season.encode());
    }
    playerId = id;
    rating = player['rating'] as int? ?? rating;
    coins = player['coins'] as int? ?? coins;

    _ws.playerId = playerId;
    _ws.displayName = displayName;
    _prefs.playerId = playerId;
    _prefs.displayName = displayName;
    _prefs.rating = rating;
    _prefs.coins = coins;
    notifyListeners();
  }

  void _trackMatchResult(GameSnapshot snap) {
    if (_matchResultTracked || isSpectator) return;
    _matchResultTracked = true;
    unawaited(voiceChat.leave());
    final economyEligible = !localMatchActive && !currentMatchIsBot;
    _localBotTimer?.cancel();
    _localBotTimer = null;
    _quickMatchTimer?.cancel();
    _quickMatchTimer = null;
    localMatchActive = false;
    final previousCoins = coins;
    final previousRating = rating;
    final checkpoint = _seasonAtStart ?? SeasonCheckpoint(season, wins);
    gamesPlayed++;
    final won = snap.didWin(playerId);
    final forfeited = snap.forfeitedBy(playerId);
    if (!forfeited &&
        season.finish(snap, playerId,
            cup: isCupMatch && _cupQuarter == season.quarter,
            extreme: currentMatchIsBot &&
                activeDifficulty == 'extreme' &&
                snap.mode != snakesLaddersMode)) {
      _saveSeason();
    }
    if (won) {
      SoundService.success();
      if (economyEligible) {
        wins++;
        unawaited(PlayGamesService.instance.reportOnlineWin(wins));
        rating = (rating + 12).clamp(0, 9999);
        coins += GameEconomy.onlineWinCoins;
      }
    } else {
      if (!snap.isDraw) SoundService.warning();
      if (economyEligible) {
        if (!snap.isDraw || forfeited) rating = (rating - 6).clamp(0, 9999);
        if (!forfeited) coins += GameEconomy.onlineFinishCoins;
      }
    }
    lastMatchRewards = MatchRewards(
        coins: coins - previousCoins,
        rating: rating - previousRating,
        progress: checkpoint.result(season, wins),
        practice: !economyEligible);
    final opponents = snap.seats
        .where((seat) => seat.playerId != playerId)
        .map(publicSeatName)
        .join(', ');
    final entry = MatchHistoryEntry(
      id: snap.roomId.isEmpty
          ? 'local_${DateTime.now().millisecondsSinceEpoch}'
          : snap.roomId,
      mode: snap.mode,
      won: won,
      draw: snap.isDraw && !forfeited,
      practice: !economyEligible,
      playedAt: DateTime.now().millisecondsSinceEpoch,
      finishRank: won ? 1 : 0,
      ratingDelta: rating - previousRating,
      coinsDelta: coins - previousCoins,
      opponents: opponents,
    );
    matchHistory = [entry, ...matchHistory.where((item) => item.id != entry.id)]
        .take(20)
        .toList(growable: false);
    _persistMatchHistory();
    _prefs.gamesPlayed = gamesPlayed;
    _prefs.wins = wins;
    _prefs.rating = rating;
    _prefs.coins = coins;
    _ws.disconnect();
    _clearActiveRoom();
    lastRollValue = 0;
    lastRollPlayerId = null;
    notifyListeners();
    if (economyEligible) unawaited(refreshSocial());
  }

  void _scheduleResults(Duration delay) {
    if (_resultsTimer != null) return;
    final generation = _matchGeneration;
    _resultsTimer = Timer(delay, () {
      if (_disposed ||
          generation != _matchGeneration ||
          lastSnapshot?.status != 'finished') return;
      navigateTo('/results');
    });
  }

  void _resetLiveMatch() {
    _cupOpponent = null;
    _cupDifficulty = null;
    _cupQuarter = null;
    unawaited(voiceChat.leave());
    _cancelPendingTicket();
    _matchGeneration++;
    _quickMatchTimer?.cancel();
    _quickMatchTimer = null;
    _resultsTimer?.cancel();
    _resultsTimer = null;
    _wsSub?.cancel();
    _wsSub = null;
    _matchmakingTimer?.cancel();
    _matchmakingTimer = null;
    _localBotTimer?.cancel();
    _localBotTimer = null;
    _autoRollTimer?.cancel();
    _autoRollTimer = null;
    _autoMoveTimer?.cancel();
    _autoMoveTimer = null;
    _roomReadyTimer?.cancel();
    _roomReadyTimer = null;
    _wsConnectionSub?.cancel();
    _wsConnectionSub = null;
    _wsPhaseSub?.cancel();
    _wsPhaseSub = null;
    connecting = false;
    localMatchActive = false;
    isSpectator = false;
    roomConnectionPhase = SocketConnectionPhase.idle;
    _ws.disconnect();
    _clearActiveRoom();
    lastSnapshot = null;
    privateInviteCode = null;
    lastRollValue = 0;
    lastRollPlayerId = null;
    lastRollSequence = 0;
    lastReactionText = null;
    lastReactionPlayerId = null;
    reactionSequence = 0;
    _matchResultTracked = false;
    lastMatchRewards = null;
    _seasonAtStart = null;
    notifyListeners();
  }

  void _clearActiveRoom() {
    _prefs.activeRoomSocketPath = null;
    _prefs.activeRoomMode = null;
    _prefs.activeRoomCode = null;
    _prefs.activeRoomSpectator = false;
  }

  void _persistMatchHistory() {
    _prefs.matchHistoryJson =
        jsonEncode(matchHistory.map((entry) => entry.toJson()).toList());
  }

  bool _canAct() {
    if (playerId == null) {
      _setStatus('Match is not connected.');
      return false;
    }
    if (!localMatchActive && !_ws.isConnected) {
      _setStatus('Reconnecting to your table...');
      return false;
    }
    if (lastSnapshot == null) {
      _setStatus('Waiting for room state...');
      return false;
    }
    return true;
  }

  bool _isMyTurn() {
    if (lastSnapshot == null || playerId == null) return false;
    final mySeat = lastSnapshot!.seats
            .where((s) => s.playerId == playerId)
            .map((s) => s.seat)
            .firstOrNull ??
        -1;
    return mySeat >= 0 &&
        mySeat == lastSnapshot!.currentTurnSeat &&
        lastSnapshot!.status == 'playing';
  }

  bool _hasDiceValue() => (lastSnapshot?.diceValue ?? 0) > 0;

  int? get mySeat => lastSnapshot?.seats
      .where((s) => s.playerId == playerId)
      .map((s) => s.seat)
      .firstOrNull;

  String _chooseBest(List<String> moves) {
    String best = moves.first;
    int bestScore = -1;
    final snapshot = lastSnapshot;
    for (final id in moves) {
      final score = snapshot == null ? -1 : _scoreLocalMove(snapshot, id);
      if (score > bestScore) {
        bestScore = score;
        best = id;
      }
    }
    return best;
  }

  String _playerName(Map<String, dynamic>? snap, String targetId) {
    if (targetId.isEmpty) return 'Player';
    final seats = (snap?['seats'] ??
        lastSnapshot?.seats
            .map((s) => {
                  'playerId': s.playerId,
                  'displayName': s.displayName,
                  'isBot': s.isBot,
                  'seat': s.seat,
                })
            .toList()) as List<dynamic>?;
    if (seats == null) return 'Player';
    for (final s in seats) {
      if (s is Map && s['playerId'] == targetId) {
        return publicDisplayName(
          s['displayName'] as String?,
          playerId: s['playerId'] as String?,
          seat: s['seat'] as int?,
          isFallback: s['isBot'] == true,
        );
      }
    }
    return 'Player';
  }

  int _readInt(dynamic value, {required int fallback}) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? fallback;
    return fallback;
  }

  void _setStatus(String text) {
    statusText = text;
    notifyListeners();
  }

  // ── HTTP helper ────────────────────────────────────────────────────────────

  // ignore: unused_element
  void _post(
    String path,
    Map<String, dynamic> payload,
    FutureOr<void> Function(Map<String, dynamic>) onSuccess, {
    void Function()? onError,
  }) {
    final generation = _matchGeneration;
    _matchmakingClient
        .post(
          Uri.parse('$_backendUrl$path'),
          headers: _authorizedHeaders(),
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 6))
        .then((r) async {
      if (!_isCurrentSearch(generation)) {
        if (!_disposed &&
            path == '/api/v1/matchmaking/quick' &&
            r.statusCode == 200) {
          final stale = jsonDecode(r.body) as Map<String, dynamic>;
          final ticket = stale['ticketId'] as String?;
          if (stale['status'] == 'waiting' &&
              ticket != null &&
              ticket.isNotEmpty) {
            unawaited(_cancelServerTicket(ticket));
          }
        }
        return;
      }
      if (r.statusCode >= 400) {
        if (onError != null) {
          onError();
        } else {
          _setStatus('HTTP error ${r.statusCode}');
        }
        return;
      }
      await onSuccess(jsonDecode(r.body) as Map<String, dynamic>);
    }).catchError((_) {
      if (!_isCurrentSearch(generation)) return;
      if (onError != null) {
        onError();
      } else {
        _setStatus('Request failed.');
      }
    });
  }

  Future<void> syncSocialProfile({bool notify = true}) async {
    _ensurePlayerIdentity();
    try {
      await _requestJson(
        'POST',
        '/api/v1/social/profile',
        body: {
          'playerId': playerId,
          'displayName': displayName,
          'countryCode': countryCode,
          'avatarKey': 'preset_$avatarPreset',
          'age': age,
        },
      );
      socialError = '';
    } catch (error) {
      socialError = _cleanApiError(error);
    }
    if (notify) notifyListeners();
  }

  Future<void> refreshSocial({bool notify = true}) async {
    _ensurePlayerIdentity();
    socialLoading = true;
    final rewardRevision = _rewardRevision;
    final requestedOwner = _rewardAccount;
    if (notify) notifyListeners();
    try {
      final json = await _requestJson(
        'GET',
        '/api/v1/social/overview',
        query: {'playerId': playerId!},
      );
      if (_disposed || requestedOwner != _rewardAccount) return;
      friends = _socialPlayers(json['friends']);
      unawaited(tables.refresh());
      recentOpponents = _socialPlayers(json['recentOpponents']);
      incomingFriendRequests = _socialPlayers(json['incomingRequests']);
      outgoingFriendRequests = _socialPlayers(json['outgoingRequests']);
      final giftsRaw = json['receivedGifts'] as List<dynamic>? ?? const [];
      receivedFriendGifts = giftsRaw
          .whereType<Map<String, dynamic>>()
          .map(ReceivedFriendGift.fromJson)
          .where((gift) => gift.id.isNotEmpty)
          .toList(growable: false);
      final productsRaw = json['ownedProductIds'] as List<dynamic>? ?? const [];
      ownedProductIds = productsRaw
          .whereType<String>()
          .map((product) => product.trim())
          .where((product) => product.isNotEmpty)
          .toSet();
      final historyRaw = json['matchHistory'] as List<dynamic>? ?? const [];
      final onlineHistory = historyRaw
          .whereType<Map<String, dynamic>>()
          .map(MatchHistoryEntry.fromJson)
          .where((entry) => entry.id.isNotEmpty)
          .toList(growable: false);
      final practiceHistory = matchHistory.where((entry) => entry.practice);
      matchHistory = [...onlineHistory, ...practiceHistory]
        ..sort((a, b) => b.playedAt.compareTo(a.playedAt));
      matchHistory = matchHistory.take(20).toList(growable: false);
      _persistMatchHistory();
      final clubsRaw = json['clubs'] as List<dynamic>? ?? const [];
      clubs = clubsRaw
          .whereType<Map<String, dynamic>>()
          .map(ClubSummary.fromJson)
          .where((club) => club.id.isNotEmpty)
          .toList(growable: false);
      final currentClubRaw = json['currentClub'];
      currentClub = currentClubRaw is Map<String, dynamic>
          ? ClubSummary.fromJson(currentClubRaw)
          : null;
      if (!isBoardThemeUnlocked(snakesBoardTheme)) {
        snakesBoardTheme = 'carnival';
        _prefs.snakesBoardTheme = snakesBoardTheme;
      }
      if (!isBoardThemeUnlocked(ludoBoardTheme)) {
        ludoBoardTheme = 'carnival';
        _prefs.ludoBoardTheme = ludoBoardTheme;
      }
      if (!isDiceSkinUnlocked(diceSkin)) {
        diceSkin = 'classic';
        _prefs.diceSkin = diceSkin;
      }
      if (!isAvatarUnlocked(avatarPreset)) {
        avatarPreset = 0;
        _prefs.avatarPreset = avatarPreset;
      }
      final serverCoins = _readInt(json['coins'], fallback: coins);
      // A slower lobby refresh must not undo a newer daily claim.
      if (serverCoins >= 0 && rewardRevision == _rewardRevision) {
        final daily = json['daily'];
        if (daily is Map<String, dynamic> &&
            daily['periodKey'] == _todayKey()) {
          _cacheDaily(daily);
        }
        rating = _readInt(json['rating'], fallback: rating);
        _prefs.rating = rating;
        coins = serverCoins;
        _prefs.coins = coins;
      }
      gamesPlayed = _readInt(json['gamesPlayed'], fallback: gamesPlayed);
      wins = _readInt(json['wins'], fallback: wins);
      _availableGoldChests = _readInt(
        json['availableGoldChests'],
        fallback: _availableGoldChests,
      );
      _prefs.gamesPlayed = gamesPlayed;
      _prefs.wins = wins;
      economySynced = true;
      socialError = '';
    } catch (error) {
      socialError = _cleanApiError(error);
    } finally {
      socialLoading = false;
      if (notify) notifyListeners();
    }
  }

  Future<String> requestFriend(String targetPlayerId) async {
    return _socialMutation(
      '/api/v1/social/friends/request',
      targetPlayerId: targetPlayerId,
      success: 'Friend request sent.',
    );
  }

  Future<String> acceptFriend(String targetPlayerId) async {
    return _socialMutation(
      '/api/v1/social/friends/accept',
      targetPlayerId: targetPlayerId,
      success: 'Friend request accepted.',
    );
  }

  Future<String> removeFriend(String targetPlayerId) async {
    return _socialMutation(
      '/api/v1/social/friends/remove',
      targetPlayerId: targetPlayerId,
      success: 'Friend removed.',
    );
  }

  Future<String> sendFriendGift(String targetPlayerId, String giftId) async {
    try {
      final json = await _requestJson(
        'POST',
        '/api/v1/social/gifts',
        body: {
          'playerId': playerId,
          'targetPlayerId': targetPlayerId,
          'giftId': giftId,
        },
      );
      coins = _readInt(json['coins'], fallback: coins);
      _prefs.coins = coins;
      socialError = '';
      notifyListeners();
      return 'Gift sent.';
    } catch (error) {
      final message = _cleanApiError(error);
      socialError = message;
      notifyListeners();
      return message;
    }
  }

  Future<String> loadFriendMessages() async {
    if (!canUseChat) return 'Friends chat is available for age 13+ profiles.';
    try {
      final json = await _requestJson(
        'GET',
        '/api/v1/social/messages',
        query: {'playerId': playerId!},
      );
      final raw = json['messages'] as List<dynamic>? ?? const [];
      friendMessages = raw
          .whereType<Map<String, dynamic>>()
          .map(FriendChatMessage.fromJson)
          .toList(growable: false);
      socialError = '';
      notifyListeners();
      return '';
    } catch (error) {
      final message = _cleanApiError(error);
      socialError = message;
      notifyListeners();
      return message;
    }
  }

  Future<String> sendFriendMessage(String message) async {
    if (!canUseChat) return 'Friends chat is available for age 13+ profiles.';
    final clean = message.trim();
    if (clean.isEmpty) return 'Enter a message first.';
    try {
      await _requestJson(
        'POST',
        '/api/v1/social/messages',
        body: {'playerId': playerId, 'message': clean},
      );
      await loadFriendMessages();
      return '';
    } catch (error) {
      final result = _cleanApiError(error);
      socialError = result;
      notifyListeners();
      return result;
    }
  }

  Future<String> _socialMutation(
    String path, {
    required String targetPlayerId,
    required String success,
  }) async {
    try {
      await _requestJson(
        'POST',
        path,
        body: {
          'playerId': playerId,
          'targetPlayerId': targetPlayerId,
        },
      );
      await refreshSocial();
      return success;
    } catch (error) {
      final message = _cleanApiError(error);
      socialError = message;
      notifyListeners();
      return message;
    }
  }

  Future<Map<String, dynamic>> _requestJson(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    if (authToken == null || authToken!.isEmpty) {
      await _ensureAuthenticatedIdentity();
    }
    final uri = Uri.parse('$_backendUrl$path').replace(queryParameters: query);
    final response = method == 'GET'
        ? await http
            .get(uri, headers: _authorizedHeaders())
            .timeout(const Duration(seconds: 7))
        : await http
            .post(
              uri,
              headers: _authorizedHeaders(),
              body: jsonEncode(body ?? const <String, dynamic>{}),
            )
            .timeout(const Duration(seconds: 7));
    final decoded = response.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode >= 400) {
      throw StateError(decoded['error'] as String? ??
          'Request failed (${response.statusCode}).');
    }
    return decoded;
  }

  Future<String?> prepareStorePurchase() {
    final pending = _storeAccountFuture;
    if (pending != null) return pending;
    final request = _prepareStorePurchase();
    _storeAccountFuture = request;
    return request.whenComplete(() {
      if (identical(_storeAccountFuture, request)) _storeAccountFuture = null;
    });
  }

  Future<void> _recoverStoreAccount(Map<String, dynamic> context) async {
    final proof = context['signedAppTransaction'] as String? ?? '';
    if (proof.isEmpty)
      throw StateError('App Store account proof is unavailable.');
    final response = await http
        .post(
          Uri.parse('$_backendUrl/api/v1/auth/app-store'),
          headers: _authorizedHeaders(),
          body: jsonEncode({'signedAppTransaction': proof}),
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200)
      throw StateError('App Store account recovery is unavailable.');
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final token = data['token'] as String? ?? '';
    final player = data['player'] as Map<String, dynamic>?;
    if (token.isEmpty || player == null || _disposed)
      throw StateError('Invalid purchasing account.');
    if (player['id'] != playerId && lastSnapshot?.status == 'playing') {
      throw StateError(
        'Finish the current match before restoring another purchasing account.',
      );
    }
    authToken = token;
    _prefs.authToken = token;
    _ws.authToken = token;
    _applyPlayer(player, restoring: true);
    age = _readInt(player['age'], fallback: age);
    _prefs.age = age;
    countryCode = player['countryCode'] as String? ?? countryCode;
    _prefs.countryCode = countryCode;
    await refreshSocial();
  }

  Future<String?> _prepareStorePurchase() async {
    if (AppPlatformService.isIOS) {
      try {
        final context = await AppPlatformService.storeAccountContext(
          refresh: true,
        ).timeout(const Duration(seconds: 20));
        final environment = context?['environment'];
        if (context == null ||
            (environment != 'Production' && environment != 'Sandbox'))
          return null;
        final backend = environment == 'Sandbox'
            ? _sandboxBackendUrl
            : _configuredBackendUrl;
        if (backend != _backendUrl) {
          if (lastSnapshot?.status == 'playing' || connecting) return null;
          _backendUrl = backend;
          _prefs.accountBackend = backend;
          authToken = null;
          playerId = null;
          _prefs.authToken = null;
          _prefs.playerId = null;
          _prefs.activeRoomSocketPath = null;
          _ws.authToken = null;
        }
        _storeAccountContext = context;
        await _ensureAuthenticatedIdentity();
        await _recoverStoreAccount(context);
      } catch (_) {
        return null;
      }
    }
    await _ensureAuthenticatedIdentity();
    final account = playerId;
    final token = authToken;
    if (_disposed ||
        account == null ||
        account.isEmpty ||
        account.startsWith('local_') ||
        token == null ||
        token.isEmpty) {
      return null;
    }
    try {
      final session = await _requestJson('GET', '/api/v1/auth/session');
      if (!_disposed &&
          playerId == account &&
          authToken == token &&
          session['playerId'] == account) {
        return account;
      }
    } catch (_) {
      // Never open paid checkout when the delivery account cannot be verified.
    }
    return null;
  }

  Future<String> verifyGooglePlayPurchase({
    required String productId,
    required String purchaseToken,
  }) =>
      _verifyStorePurchase(
        productId: productId,
        path: '/api/v1/purchases/google-play/verify',
        evidence: {'purchaseToken': purchaseToken},
      );

  Future<String> verifyAppStorePurchase({
    required String productId,
    required String signedTransaction,
  }) =>
      _verifyStorePurchase(
        productId: productId,
        path: '/api/v1/purchases/app-store/verify',
        evidence: {'signedTransaction': signedTransaction},
      );

  Future<String> _verifyStorePurchase({
    required String productId,
    required String path,
    required Map<String, String> evidence,
  }) async {
    try {
      final response = await _requestJson(
        'POST',
        path,
        body: {'productId': productId, ...evidence},
      );
      if (response['verified'] != true) {
        return '${AppPlatformService.storeName} could not verify this purchase.';
      }
      coins = _readInt(response['coins'], fallback: coins);
      _prefs.coins = coins;
      final products =
          response['ownedProductIds'] as List<dynamic>? ?? const [];
      ownedProductIds = products
          .whereType<String>()
          .map((product) => product.trim())
          .where((product) => product.isNotEmpty)
          .toSet();
      socialError = '';
      notifyListeners();
      return '';
    } catch (error) {
      final message = _cleanApiError(error);
      socialError = message;
      notifyListeners();
      return message;
    }
  }

  Map<String, String> _authorizedHeaders() {
    final headers = <String, String>{'Content-Type': 'application/json'};
    final token = authToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  List<SocialPlayer> _socialPlayers(dynamic value) {
    final raw = value as List<dynamic>? ?? const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(SocialPlayer.fromJson)
        .where((player) => player.id.isNotEmpty)
        .toList(growable: false);
  }

  String _cleanApiError(Object error) {
    final message = error.toString().replaceFirst('Bad state: ', '').trim();
    return message.isEmpty ? 'Could not reach the social service.' : message;
  }

  void toggleDarkMode() {
    SoundService.tap();
    isDarkMode = !isDarkMode;
    _prefs.isDarkMode = isDarkMode;
    notifyListeners();
  }

  String get matchDifficultyLabel {
    switch (activeDifficulty) {
      case 'easy':
        return 'Easy';
      case 'hard':
        return 'Hard';
      case 'extreme':
        return 'Extreme';
      case 'medium':
      default:
        return 'Medium';
    }
  }

  bool get canUseChat => age >= 13;

  void setMatchDifficulty(String value) {
    final normalized = _normalizeDifficulty(value);
    if (normalized == matchDifficulty) return;
    SoundService.tap();
    matchDifficulty = normalized;
    _prefs.matchDifficulty = matchDifficulty;
    notifyListeners();
  }

  void setSnakesBoardTheme(String value) {
    final normalized = _normalizeSnakesBoardTheme(value);
    if (!isBoardThemeUnlocked(normalized)) {
      _setStatus(boardThemeUnlockLabel(normalized));
      return;
    }
    if (normalized == snakesBoardTheme) return;
    SoundService.tap();
    snakesBoardTheme = normalized;
    _prefs.snakesBoardTheme = snakesBoardTheme;
    notifyListeners();
  }

  void setLudoBoardTheme(String value) {
    final normalized = _normalizeLudoBoardTheme(value);
    if (!isBoardThemeUnlocked(normalized)) {
      _setStatus(boardThemeUnlockLabel(normalized));
      return;
    }
    if (normalized == ludoBoardTheme) return;
    SoundService.tap();
    ludoBoardTheme = normalized;
    _prefs.ludoBoardTheme = ludoBoardTheme;
    notifyListeners();
  }

  void setSoundtrack(String value) {
    final normalized = SoundtrackCatalog.normalize(value);
    final selectionChanged = normalized != soundtrackId || !musicEnabled;
    soundtrackId = normalized;
    musicEnabled = true;
    _prefs.soundtrackId = soundtrackId;
    _prefs.musicEnabled = true;
    unawaited(_soundtrack.select(activeTrack));
    if (selectionChanged) notifyListeners();
  }

  void setMusicEnabled(bool value) {
    if (musicEnabled == value) return;
    SoundService.tap();
    musicEnabled = value;
    _prefs.musicEnabled = musicEnabled;
    unawaited(_soundtrack.setEnabled(musicEnabled));
    notifyListeners();
  }

  void setSoundEffectsEnabled(bool value) {
    if (soundEffectsEnabled == value) return;
    soundEffectsEnabled = value;
    _prefs.soundEffectsEnabled = value;
    SoundService.configure(sound: value, haptics: hapticsEnabled);
    if (value) SoundService.success();
    notifyListeners();
  }

  void setHapticsEnabled(bool value) {
    if (hapticsEnabled == value) return;
    hapticsEnabled = value;
    _prefs.hapticsEnabled = value;
    SoundService.configure(sound: soundEffectsEnabled, haptics: value);
    if (value) SoundService.tap();
    notifyListeners();
  }

  void setReducedMotionEnabled(bool value) {
    reducedMotionEnabled = value;
    _prefs.reducedMotionEnabled = value;
    notifyListeners();
  }

  void setHighContrastEnabled(bool value) {
    highContrastEnabled = value;
    _prefs.highContrastEnabled = value;
    notifyListeners();
  }

  void setLargeTextEnabled(bool value) {
    largeTextEnabled = value;
    _prefs.largeTextEnabled = value;
    notifyListeners();
  }

  void markSnakesTutorialSeen() {
    snakesTutorialSeen = true;
    _prefs.snakesTutorialSeen = true;
  }

  void markGameTutorialSeen() {
    if (gameTutorialSeen) return;
    gameTutorialSeen = true;
    _prefs.gameTutorialSeen = true;
    notifyListeners();
  }

  String get _rewardAccount => '$_backendUrl|$playerId';

  bool get canClaimDailyReward =>
      _dailyRewardOwner != _rewardAccount || lastDailyRewardDate != _todayKey();

  int _lastStreakDay = 1;
  int get streakDay {
    if (_dailyRewardOwner != _rewardAccount) return 1;
    if (lastDailyRewardDate == _todayKey()) return _lastStreakDay;
    final yesterday = DateTime.now().toUtc().subtract(const Duration(days: 1));
    return SeasonProgress.utcDay(yesterday) == lastDailyRewardDate
        ? _lastStreakDay % 7 + 1
        : 1;
  }

  int get dailyRewardAmount => GameEconomy.dailySchedule[streakDay - 1];

  void _cacheDaily(Map<String, dynamic> data, {bool receipt = false}) {
    final period = DateTime.tryParse(data['periodKey'].toString());
    if (period == null) return;
    final today = receipt || data['claimed'] == true;
    final day = _readInt(data['streakDay'], fallback: 1).clamp(1, 7);
    _lastStreakDay = today
        ? day
        : day == 1
            ? 1
            : day - 1;
    lastDailyRewardDate = today
        ? data['periodKey'] as String
        : day == 1
            ? ''
            : DateTime.utc(period.year, period.month, period.day - 1)
                .toIso8601String()
                .substring(0, 10);
    _dailyRewardOwner = _rewardAccount;
    _prefs.dailyRewardOwner = _rewardAccount;
    _prefs.lastDailyRewardDate = lastDailyRewardDate;
    _prefs.streakDay = _lastStreakDay;
    _notifyAtDailyReset();
  }

  void _notifyAtDailyReset() {
    final now = DateTime.now().toUtc();
    final tomorrow = DateTime.utc(now.year, now.month, now.day + 1);
    _rewardReset?.cancel();
    _rewardReset = Timer(tomorrow.difference(now), () {
      if (_disposed) return;
      _notifyAtDailyReset();
      notifyListeners();
    });
  }

  Future<DailyRewardResult> claimDailyReward() {
    final pending = _pendingDailyReward;
    if (pending != null) return pending;
    if (!canClaimDailyReward) {
      return Future.value(DailyRewardResult.alreadyClaimed);
    }
    SoundService.tap();
    return _pendingDailyReward = _claimDailyReward().whenComplete(() {
      _pendingDailyReward = null;
    });
  }

  Future<DailyRewardResult> _claimDailyReward() async {
    try {
      await _ensureAuthenticatedIdentity();
      if (_disposed ||
          authToken == null ||
          authToken!.isEmpty ||
          playerId == null ||
          playerId!.isEmpty) {
        return DailyRewardResult.unavailable;
      }
      final owner = _rewardAccount;
      final json = await _requestJson(
        'POST',
        '/api/v1/social/rewards/daily',
        body: {'playerId': playerId},
      );
      final claimed = json['claimed'];
      final period = json['periodKey'];
      final balance = json['coins'];
      if (_disposed ||
          owner != _rewardAccount ||
          claimed is! bool ||
          period is! String ||
          period.length != 10 ||
          DateTime.tryParse(period) == null ||
          balance is! int ||
          balance < 0) {
        return DailyRewardResult.unavailable;
      }
      // The server's wallet and UTC period are authoritative, including
      // when a retry confirms a claim that succeeded on another device.
      _rewardRevision++;
      coins = balance;
      _prefs.coins = coins;
      _cacheDaily(json, receipt: true);
      notifyListeners();
      return claimed
          ? DailyRewardResult.claimed
          : DailyRewardResult.alreadyClaimed;
    } catch (_) {
      return DailyRewardResult.unavailable;
    }
  }

  void grantRewardedShopPoints({
    int amount = GameEconomy.rewardedShopPoints,
  }) {
    if (amount <= 0) return;
    coins += amount;
    _prefs.coins = coins;
    notifyListeners();
  }

  void grantRewardedLevelComplete({
    int points = GameEconomy.rewardedLevelPoints,
    int energyAmount = GameEconomy.rewardedLevelEnergy,
  }) {
    if (points <= 0 && energyAmount <= 0) return;
    coins += math.max(0, points);
    energy += math.max(0, energyAmount);
    _prefs.coins = coins;
    _prefs.energy = energy;
    notifyListeners();
  }

  int get availableGoldChests => economySynced
      ? _availableGoldChests
      : math.max(
          0,
          (wins ~/ GameEconomy.winsPerGoldChest) - claimedGoldChests,
        );

  Future<bool> claimGoldChest() async {
    try {
      final json = await _requestJson(
        'POST',
        '/api/v1/social/rewards/gold-chest',
        body: {'playerId': playerId},
      );
      coins = _readInt(json['coins'], fallback: coins);
      _availableGoldChests = _readInt(
        json['availableGoldChests'],
        fallback: math.max(0, availableGoldChests - 1),
      );
      economySynced = true;
      claimedGoldChests++;
      _prefs.claimedGoldChests = claimedGoldChests;
      _prefs.coins = coins;
      socialError = '';
      notifyListeners();
      return json['claimed'] == true;
    } catch (error) {
      socialError = _cleanApiError(error);
      notifyListeners();
      return false;
    }
  }

  void setTokenStyle(TokenStyle style) {
    if (tokenStyle == style) return;
    SoundService.tap();
    tokenStyle = style;
    _prefs.tokenStyle = style.name;
    notifyListeners();
  }

  void setDiceSkin(String value) {
    final normalized = _normalizeDiceSkin(value);
    if (!isDiceSkinUnlocked(normalized)) {
      _setStatus(diceSkinUnlockLabel(normalized));
      return;
    }
    if (normalized == diceSkin) return;
    SoundService.tap();
    diceSkin = normalized;
    _prefs.diceSkin = diceSkin;
    notifyListeners();
  }

  bool isDiceSkinPremium(String value) =>
      _premiumDicePrices.containsKey(_normalizeDiceSkin(value));

  bool isBoardThemePremium(String value) =>
      _premiumBoardPrices.containsKey(_normalizeSnakesBoardTheme(value));

  String? diceSkinPremiumPrice(String value) =>
      _premiumDicePrices[_normalizeDiceSkin(value)];

  String? boardThemePremiumPrice(String value) =>
      _premiumBoardPrices[_normalizeSnakesBoardTheme(value)];

  int diceSkinRequiredWins(String value) =>
      _diceUnlockWins[_normalizeDiceSkin(value)] ?? 0;

  int boardThemeRequiredWins(String value) =>
      _boardUnlockWins[_normalizeSnakesBoardTheme(value)] ?? 0;

  bool isDiceSkinUnlocked(String value) {
    final normalized = _normalizeDiceSkin(value);
    if (isDiceSkinPremium(normalized)) {
      return ownedProductIds.contains('dice.$normalized');
    }
    return wins >= diceSkinRequiredWins(normalized);
  }

  bool isBoardThemeUnlocked(String value) {
    final normalized = _normalizeSnakesBoardTheme(value);
    if (isBoardThemePremium(normalized)) {
      return ownedProductIds.contains('board.$normalized');
    }
    return wins >= boardThemeRequiredWins(normalized);
  }

  String diceSkinUnlockLabel(String value) {
    final normalized = _normalizeDiceSkin(value);
    if (isDiceSkinUnlocked(normalized)) return 'Dice unlocked.';
    final premium = diceSkinPremiumPrice(normalized);
    if (premium != null) return 'Premium dice unlocks with $premium.';
    final needed = diceSkinRequiredWins(normalized);
    final left = math.max(0, needed - wins);
    return left == 0
        ? 'Dice unlocked.'
        : 'Win $left more ${left == 1 ? 'game' : 'games'} to unlock this dice.';
  }

  String boardThemeUnlockLabel(String value) {
    final normalized = _normalizeSnakesBoardTheme(value);
    if (isBoardThemeUnlocked(normalized)) return 'Board unlocked.';
    final premium = boardThemePremiumPrice(normalized);
    if (premium != null) return 'Premium board unlocks with $premium.';
    final needed = boardThemeRequiredWins(normalized);
    final left = math.max(0, needed - wins);
    return left == 0
        ? 'Board unlocked.'
        : 'Win $left more ${left == 1 ? 'game' : 'games'} to unlock this board.';
  }

  Future<String> joinClub(String clubId) async {
    try {
      await _requestJson(
        'POST',
        '/api/v1/social/clubs/join',
        body: {'clubId': clubId},
      );
      await refreshSocial();
      return 'Club joined.';
    } catch (error) {
      final message = _cleanApiError(error);
      socialError = message;
      notifyListeners();
      return message;
    }
  }

  Future<String> leaveClub() async {
    try {
      await _requestJson('POST', '/api/v1/social/clubs/leave');
      await refreshSocial();
      return 'Club left.';
    } catch (error) {
      final message = _cleanApiError(error);
      socialError = message;
      notifyListeners();
      return message;
    }
  }

  bool isAvatarUnlocked(int preset) {
    final avatar = avatarForPreset(preset);
    switch (avatar.rarity) {
      case AvatarRarity.common:
        return true;
      case AvatarRarity.rare:
        return wins >= avatar.requiredWins;
      case AvatarRarity.premium:
        return ownedProductIds.contains('avatar.${avatar.id}');
    }
  }

  String avatarUnlockLabel(int preset) {
    final avatar = avatarForPreset(preset);
    switch (avatar.rarity) {
      case AvatarRarity.common:
        return 'Included';
      case AvatarRarity.rare:
        final left = math.max(0, avatar.requiredWins - wins);
        return left == 0
            ? 'Unlocked'
            : 'Win $left more ${left == 1 ? 'game' : 'games'}';
      case AvatarRarity.premium:
        if (isAvatarUnlocked(preset)) return 'Owned';
        return avatar.price ?? 'Premium';
    }
  }

  String rewardEconomySummary() {
    final unlocks = <({int atWins, String label})>[
      for (final entry in _diceUnlockWins.entries)
        if (entry.value > 0) (atWins: entry.value, label: '${entry.key} dice'),
      for (final entry in _boardUnlockWins.entries)
        if (entry.value > 0)
          (atWins: entry.value, label: '${entry.key} board skin'),
      for (final avatar in profileAvatarCatalog)
        if (avatar.rarity == AvatarRarity.rare)
          (atWins: avatar.requiredWins, label: '${avatar.label} avatar'),
    ]..sort((a, b) => a.atWins.compareTo(b.atWins));
    final next = unlocks.where((unlock) => unlock.atWins > wins).firstOrNull;
    if (next == null) {
      return 'All win-tier cosmetics are unlocked. Premium cosmetics remain optional.';
    }
    final left = next.atWins - wins;
    return 'Next unlock: ${next.label} in $left ${left == 1 ? 'online win' : 'online wins'}.';
  }

  void setAutoRollEnabled(bool value) {
    if (autoRollEnabled == value) return;
    SoundService.tap();
    autoRollEnabled = value;
    _prefs.autoRollEnabled = autoRollEnabled;
    _autoRollTimer?.cancel();
    _autoRollTimer = null;
    if (value) {
      _scheduleAutoRoll(delay: const Duration(milliseconds: 220));
      _setStatus(
          'Auto roll enabled. Choose a goti when more than one can move.');
    } else {
      if (lastSnapshot?.mode != snakesLaddersMode) _autoMoveTimer?.cancel();
      _setStatus('Auto roll disabled.');
    }
  }

  String publicSeatName(SeatState seat) => publicDisplayName(
        seat.displayName,
        playerId: seat.playerId,
        seat: seat.seat,
        isFallback: seat.isBot,
      );

  String publicDisplayName(
    String? raw, {
    String? playerId,
    int? seat,
    bool isFallback = false,
  }) {
    if (isCupMatch && isFallback && playerId == 'local_bot_1')
      return _cupOpponent!;
    // Use seat metadata, never a substring of a human player's name.
    if (isFallback ||
        (playerId?.startsWith('bot_') ?? false) ||
        (playerId?.startsWith('local_bot_') ?? false)) {
      final bots = lastSnapshot?.seats.where((s) => s.isBot).toList();
      if (bots != null && bots.length > 1) {
        final index = bots.indexWhere((s) => s.seat == seat);
        if (index >= 0) return 'Bot ${index + 1}';
      }
      return 'Bot';
    }
    final name = (raw ?? '').trim();
    if (playerId != null &&
        playerId == this.playerId &&
        (name.isEmpty || _legacyGuestName(name))) {
      return displayName;
    }
    return name.isEmpty ? 'Player' : name;
  }

  String _normalizeDifficulty(String value) {
    switch (value.trim().toLowerCase()) {
      case 'easy':
      case 'hard':
      case 'extreme':
        return value.trim().toLowerCase();
      case 'medium':
      default:
        return 'medium';
    }
  }

  String _normalizeSnakesBoardTheme(String value) {
    switch (value.trim().toLowerCase()) {
      case 'ocean':
      case 'astral':
      case 'volcano':
      case 'royal':
      case 'neon':
      case 'classic':
      case 'jungle':
        return value.trim().toLowerCase();
      case 'carnival':
      default:
        return 'carnival';
    }
  }

  String _normalizeLudoBoardTheme(String value) {
    switch (value.trim().toLowerCase()) {
      case 'ocean':
      case 'astral':
      case 'volcano':
      case 'royal':
      case 'neon':
      case 'classic':
        return value.trim().toLowerCase();
      case 'carnival':
      default:
        return 'carnival';
    }
  }

  String _normalizeDiceSkin(String value) {
    switch (value.trim().toLowerCase()) {
      case 'royal':
      case 'neon':
      case 'ruby':
      case 'emerald':
      case 'cosmic':
      case 'classic':
        return value.trim().toLowerCase();
      default:
        return 'classic';
    }
  }

  String _todayKey() =>
      DateTime.now().toUtc().toIso8601String().substring(0, 10);

  String get matchmakingRegion {
    switch (countryCode.toUpperCase()) {
      case 'IN':
      case 'PK':
      case 'BD':
      case 'LK':
        return 'south-asia';
      case 'GB':
      case 'DE':
      case 'FR':
      case 'ES':
        return 'europe';
      case 'AE':
      case 'SA':
        return 'middle-east';
      case 'AU':
        return 'east-asia';
      case 'BR':
        return 'us-east';
      case 'CA':
      case 'US':
      default:
        return 'us-east';
    }
  }

  void updateProfile({
    String? name,
    String? country,
    int? avatar,
    int? age,
    String? imagePath,
    bool clearImage = false,
  }) {
    final cleanName = name?.trim();
    if (cleanName != null && cleanName.isNotEmpty) {
      _displayNameChosen = true;
      _prefs.displayNameChosen = true;
      displayName =
          cleanName.length > 18 ? cleanName.substring(0, 18) : cleanName;
      _prefs.displayName = displayName;
      _ws.displayName = displayName;
    }
    if (country != null && country.trim().isNotEmpty) {
      countryCode = country.trim().toUpperCase();
      _prefs.countryCode = countryCode;
    }
    if (avatar != null) {
      final normalizedAvatar = avatar.clamp(0, profileAvatarCatalog.length - 1);
      if (isAvatarUnlocked(normalizedAvatar)) {
        avatarPreset = normalizedAvatar;
        _prefs.avatarPreset = avatarPreset;
        if (clearImage) {
          avatarImagePath = null;
          _prefs.avatarImagePath = null;
        }
      } else {
        _setStatus(avatarUnlockLabel(normalizedAvatar));
      }
    }
    if (age != null) {
      this.age = age.clamp(0, 120);
      _prefs.age = this.age;
    }
    if (imagePath != null && imagePath.trim().isNotEmpty) {
      avatarImagePath = imagePath;
      _prefs.avatarImagePath = imagePath;
    } else if (clearImage) {
      avatarImagePath = null;
      _prefs.avatarImagePath = null;
    }
    notifyListeners();
    unawaited(syncSocialProfile());
  }
}
