import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AppVersionInfo {
  final String versionName;
  final int buildNumber;

  const AppVersionInfo({required this.versionName, required this.buildNumber});
}

class AppPlatformService {
  static const MethodChannel _channel = MethodChannel('ludo_rush/app');
  static const String playStoreListing =
      'https://play.google.com/store/apps/details?id=com.ludorush.game';
  static const String appStoreListing =
      'https://apps.apple.com/app/id6834993861';

  static bool get isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static String get platformName => isIOS ? 'ios' : 'android';
  static String get storeName => isIOS ? 'App Store' : 'Google Play';
  static String get storeListing => isIOS ? appStoreListing : playStoreListing;

  static Future<Map<String, dynamic>?> storeAccountContext({
    bool refresh = false,
  }) async {
    if (!isIOS) return null;
    return _channel.invokeMapMethod<String, dynamic>('storeAccountContext', {
      'refresh': refresh,
    });
  }

  static Future<void> prepareAdsPrivacy() async {
    if (!isIOS) return;
    await _channel.invokeMethod<void>('prepareAdsPrivacy');
  }

  static Future<Map<String, dynamic>?> getAppStoreUpdateContext() =>
      _channel.invokeMapMethod<String, dynamic>('getAppStoreUpdateContext');

  static void listenForAdsPrivacyChanges(ValueChanged<bool> onChanged) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'adsPrivacyChanged') onChanged(call.arguments == true);
    });
  }

  static Future<bool> setAdsRuntimeAllowed(bool allowed) async =>
      await _channel.invokeMethod<bool>('setAdsRuntimeAllowed', {
        'allowed': allowed,
      }) ==
      true;

  static Future<bool> showAdPrivacyOptions() async {
    try {
      return await _channel.invokeMethod<bool>('showAdPrivacyOptions') == true;
    } catch (_) {
      return false;
    }
  }

  static Future<AppVersionInfo> getVersionInfo() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getVersionInfo',
      );
      return AppVersionInfo(
        versionName: (raw?['versionName'] as String? ?? '').trim(),
        buildNumber: _readInt(raw?['buildNumber']),
      );
    } catch (_) {
      return const AppVersionInfo(versionName: '', buildNumber: 0);
    }
  }

  static Future<bool> openUrl(String url) async {
    try {
      final result = await _channel.invokeMethod<bool>('openUrl', {'url': url});
      return result == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> requestInAppReview() async {
    await _channel.invokeMethod<void>('requestInAppReview');
  }

  static Future<bool> shareText(
    String text, {
    bool copyOnFailure = true,
  }) async {
    final value = text.trim();
    if (value.isEmpty) return false;
    try {
      final result = await _channel.invokeMethod<bool>('shareText', {
        'text': value,
      });
      if (result == true) return true;
    } catch (_) {
      // A native share sheet may not be available.
    }
    // Private invites should only reach the clipboard on an explicit copy.
    if (!copyOnFailure) return false;
    try {
      await Clipboard.setData(ClipboardData(text: value));
    } catch (_) {
      // Clipboard access can be denied by a browser or restricted platform.
    }
    return false;
  }

  static int _readInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? 0;
    return 0;
  }
}
