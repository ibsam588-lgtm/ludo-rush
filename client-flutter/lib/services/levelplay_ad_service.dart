import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';

import '../config/levelplay_ad_config.dart';
import 'ad_placement_policy.dart';
import 'app_platform_service.dart';

class LevelPlayAdService extends ChangeNotifier
    with
        LevelPlayInitListener,
        LevelPlayImpressionDataListener,
        LevelPlayInterstitialAdListener,
        LevelPlayRewardedAdListener {
  LevelPlayAdService._();

  static final LevelPlayAdService instance = LevelPlayAdService._();

  LevelPlayInterstitialAd? _interstitialAd;
  LevelPlayRewardedAd? _rewardedAd;
  Completer<bool>? _rewardCompleter;
  Completer<void>? _interstitialCloseCompleter;
  DateTime? _lastInterstitialAt;
  bool _initializing = false;
  bool _initialized = false;
  bool _interstitialShowing = false;
  bool _rewardedReady = false;
  bool _rewardedShowing = false;
  bool _rewardEarned = false;
  int _completedRounds = 0;
  bool? _iosRuntimeAllowed;
  bool _iosPrivacyAllowed = false;

  bool get isConfigured => LevelPlayAdConfig.isConfigured;
  bool get usesIosProductionPrivacy =>
      AppPlatformService.isIOS && LevelPlayAdConfig.isProduction;
  bool get supportsRewardedAds => !usesIosProductionPrivacy;
  bool get _mayServe => !usesIosProductionPrivacy || _iosPrivacyAllowed;
  bool get isInitialized => _initialized;
  bool get canShowBanner => isConfigured && _initialized && _mayServe;
  bool get canShowRewarded =>
      supportsRewardedAds && canShowBanner && _rewardedReady && !_rewardedShowing;
  bool get isFullScreenAdShowing => _interstitialShowing || _rewardedShowing;
  int get completedRounds => _completedRounds;

  void observeIosPrivacy() {
    AppPlatformService.listenForAdsPrivacyChanges(_onIosPrivacyChanged);
  }

  Future<void> setIosRuntimeAllowed(bool allowed) async {
    if (!isConfigured || _iosRuntimeAllowed == allowed) return;
    _iosRuntimeAllowed = allowed;
    if (!allowed) _onIosPrivacyChanged(false);
    try {
      final authorized = await AppPlatformService.setAdsRuntimeAllowed(allowed);
      if (_iosRuntimeAllowed == allowed) _onIosPrivacyChanged(authorized);
    } on PlatformException {
      _onIosPrivacyChanged(false);
    } on MissingPluginException {
      _onIosPrivacyChanged(false);
    }
  }

  void _onIosPrivacyChanged(bool allowed) {
    final authorized = allowed && _iosRuntimeAllowed == true;
    if (_iosPrivacyAllowed == authorized) return;
    _iosPrivacyAllowed = authorized;
    if (authorized) {
      if (_initialized) {
        _prepareInterstitial().loadAd();
      } else {
        unawaited(initialize());
      }
    } else if (!_interstitialShowing) {
      _disposeInterstitial();
    }
    notifyListeners();
  }

  LevelPlayInterstitialAd _prepareInterstitial() =>
      _interstitialAd ??= LevelPlayInterstitialAd(
        adUnitId: LevelPlayAdConfig.interstitialAdUnitId,
      )..setListener(this);

  void _disposeInterstitial() {
    final ad = _interstitialAd;
    _interstitialAd = null;
    if (ad != null) unawaited(ad.dispose());
  }

  Future<void> initialize({String? userId}) async {
    if (_initializing || _initialized || !isConfigured || !_mayServe) {
      return;
    }

    _initializing = true;
    notifyListeners();

    try {
      if (!usesIosProductionPrivacy) {
        await AppPlatformService.prepareAdsPrivacy();
      }
      LevelPlay.addImpressionDataListener(this);
      await LevelPlay.setAdaptersDebug(!LevelPlayAdConfig.isProduction);
      await LevelPlayPrivacySettings.setCOPPA(
        LevelPlayAdConfig.childDirected,
      );
      await LevelPlay.setMetaData({
        'CHARTBOOST_COPPA': [
          LevelPlayAdConfig.childDirected ? 'YES' : 'NO',
        ],
      });
      if (LevelPlayAdConfig.enableTestSuite) {
        await LevelPlay.setMetaData({
          'is_test_suite': ['enable']
        });
      }

      final cleanUserId = usesIosProductionPrivacy ? null : userId?.trim();
      var requestBuilder =
          LevelPlayInitRequest.builder(LevelPlayAdConfig.appKey);
      if (cleanUserId != null && cleanUserId.isNotEmpty) {
        requestBuilder = requestBuilder.withUserId(cleanUserId);
      }

      if (!_mayServe) {
        _initializing = false;
        notifyListeners();
        return;
      }
      _prepareInterstitial();
      if (supportsRewardedAds) {
        _rewardedAd = LevelPlayRewardedAd(
          adUnitId: LevelPlayAdConfig.rewardedAdUnitId,
        )..setListener(this);
      }

      await LevelPlay.init(
        initRequest: requestBuilder.build(),
        initListener: this,
      );
    } on PlatformException catch (error) {
      debugPrint('LevelPlay initialization failed: $error');
      _initializing = false;
      notifyListeners();
    }
  }

  Future<bool> showInterstitial({
    String placementName = 'DefaultInterstitial',
    Duration minInterval = const Duration(seconds: 90),
    bool waitForDismissal = false,
    Duration dismissalTimeout = const Duration(seconds: 90),
  }) async {
    final ad = _interstitialAd;
    if (!_initialized || !_mayServe || ad == null || _interstitialShowing) {
      return false;
    }
    final lastShownAt = _lastInterstitialAt;
    if (lastShownAt != null &&
        DateTime.now().difference(lastShownAt) < minInterval) {
      return false;
    }
    final ready = await ad.isAdReady();
    if (!_mayServe || !identical(ad, _interstitialAd)) return false;
    if (!ready) {
      ad.loadAd();
      return false;
    }

    _lastInterstitialAt = DateTime.now();
    _interstitialShowing = true;
    if (waitForDismissal) {
      _interstitialCloseCompleter = Completer<void>();
    }
    notifyListeners();

    try {
      await ad.showAd(placementName: placementName);
      if (waitForDismissal) {
        await _interstitialCloseCompleter?.future.timeout(
          dismissalTimeout,
          onTimeout: _finishInterstitial,
        );
      }
      return true;
    } on PlatformException catch (error) {
      debugPrint('LevelPlay interstitial failed: $error');
      _finishInterstitial();
      _reloadInterstitial();
      return false;
    }
  }

  Future<bool> showAfterCompletedRound({
    required bool won,
    bool waitForDismissal = false,
  }) {
    _completedRounds++;
    if (!won ||
        !AdPlacementPolicy.shouldShowAfterCompletedRound(_completedRounds)) {
      return Future.value(false);
    }
    return showInterstitial(
      placementName: 'RoundComplete',
      minInterval: Duration.zero,
      waitForDismissal: waitForDismissal,
    );
  }

  Future<bool> showRewarded({
    String placementName = 'DefaultRewarded',
    Duration timeout = const Duration(seconds: 90),
  }) async {
    if (!supportsRewardedAds ||
        !_initialized ||
        _rewardedAd == null ||
        _rewardCompleter != null ||
        _rewardedShowing) {
      return false;
    }
    if (!await _rewardedAd!.isAdReady()) {
      _rewardedAd!.loadAd();
      return false;
    }

    _rewardCompleter = Completer<bool>();
    _rewardEarned = false;
    _rewardedShowing = true;
    _rewardedReady = false;
    final rewardFuture = _rewardCompleter!.future;
    notifyListeners();
    try {
      await _rewardedAd!.showAd(placementName: placementName);
      return rewardFuture.timeout(
        timeout,
        onTimeout: () {
          _finishReward(false);
          return false;
        },
      );
    } on PlatformException catch (error) {
      debugPrint('LevelPlay rewarded ad failed: $error');
      _finishReward(false);
      _rewardedAd?.loadAd();
      return false;
    }
  }

  Future<void> launchTestSuite() async {
    if (!_initialized || LevelPlayAdConfig.isProduction) return;
    await LevelPlay.launchTestSuite();
  }

  void _loadFullScreenAds() {
    _reloadInterstitial();
    _rewardedAd?.loadAd();
  }

  void _reloadInterstitial() {
    if (_mayServe) {
      _prepareInterstitial().loadAd();
    } else {
      _disposeInterstitial();
    }
  }

  void _finishReward(bool earned) {
    final completer = _rewardCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete(earned);
    }
    _rewardCompleter = null;
    _rewardedShowing = false;
    _rewardEarned = false;
    notifyListeners();
  }

  void _finishInterstitial() {
    final completer = _interstitialCloseCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
    _interstitialCloseCompleter = null;
    _interstitialShowing = false;
    notifyListeners();
  }

  @override
  void onInitSuccess(LevelPlayConfiguration configuration) {
    _initializing = false;
    _initialized = true;
    _loadFullScreenAds();
    notifyListeners();
  }

  @override
  void onInitFailed(LevelPlayInitError error) {
    debugPrint('LevelPlay init error: $error');
    _initializing = false;
    _initialized = false;
    notifyListeners();
  }

  @override
  void onImpressionSuccess(LevelPlayImpressionData impressionData) {
    debugPrint('LevelPlay impression: $impressionData');
  }

  @override
  void onAdLoaded(LevelPlayAdInfo adInfo) {
    final adUnitId = adInfo.adUnitId;
    if (adUnitId == LevelPlayAdConfig.rewardedAdUnitId) {
      _rewardedReady = true;
    }
    notifyListeners();
  }

  @override
  void onAdLoadFailed(LevelPlayAdError error) {
    debugPrint('LevelPlay ad load failed: $error');
    notifyListeners();
  }

  @override
  void onAdDisplayed(LevelPlayAdInfo adInfo) {}

  @override
  void onAdDisplayFailed(LevelPlayAdError error, LevelPlayAdInfo adInfo) {
    if (adInfo.adUnitId == LevelPlayAdConfig.rewardedAdUnitId) {
      _finishReward(false);
      _rewardedAd?.loadAd();
    }
    if (adInfo.adUnitId == LevelPlayAdConfig.interstitialAdUnitId) {
      _finishInterstitial();
      _reloadInterstitial();
    }
  }

  @override
  void onAdClicked(LevelPlayAdInfo adInfo) {}

  @override
  void onAdClosed(LevelPlayAdInfo adInfo) {
    if (adInfo.adUnitId == LevelPlayAdConfig.rewardedAdUnitId) {
      _finishReward(_rewardEarned);
      _rewardedAd?.loadAd();
    }
    if (adInfo.adUnitId == LevelPlayAdConfig.interstitialAdUnitId) {
      _finishInterstitial();
      _reloadInterstitial();
    }
  }

  @override
  void onAdInfoChanged(LevelPlayAdInfo adInfo) {}

  @override
  void onAdRewarded(LevelPlayReward reward, LevelPlayAdInfo adInfo) {
    _rewardEarned = true;
  }
}
