import Flutter
import AVFoundation
import AppTrackingTransparency
import GameKit
import StoreKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var gameAuthenticationResult: FlutterResult?
  private let adPrivacy = LudoAdPrivacy()
  private var soundtrack: AVAudioPlayer?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    SceneDelegate.installRoomLinks(messenger)
    FlutterMethodChannel(name: "ludo_rush/soundtrack", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in
        self?.handleSoundtrack(call, result: result)
      }
    let appChannel = FlutterMethodChannel(name: "ludo_rush/app", binaryMessenger: messenger)
    appChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleAppCall(call, result: result)
    }
    adPrivacy.presenter = { [weak self] in
      guard let controller = self?.foregroundScene?.windows.first(where: { $0.isKeyWindow })?.rootViewController,
            controller.viewIfLoaded?.window != nil, controller.presentedViewController == nil else { return nil }
      return controller
    }
    adPrivacy.didChange = { allowed in appChannel.invokeMethod("adsPrivacyChanged", arguments: allowed) }
    FlutterMethodChannel(name: "ludo_rush/play_games", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in
        self?.handleGameCall(call, result: result)
      }
  }

  private var foregroundScene: UIWindowScene? {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
  }

  private var presentingController: UIViewController? {
    var controller = foregroundScene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
    while let presented = controller?.presentedViewController {
      controller = presented
    }
    return controller
  }

  private func handleAppCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "storeAccountContext":
      let refresh = arguments["refresh"] as? Bool ?? false
      Task { @MainActor in
        do {
          let proof: VerificationResult<AppTransaction>
          if refresh {
            proof = try await AppTransaction.refresh()
          } else {
            proof = try await AppTransaction.shared
          }
          guard case .verified(let transaction) = proof,
                transaction.bundleID == Bundle.main.bundleIdentifier else {
            result(FlutterError(code: "unverified_store_account", message: "The App Store could not verify this installation.", details: nil))
            return
          }
          let environment: String
          switch transaction.environment {
          case .production: environment = "Production"
          case .sandbox: environment = "Sandbox"
          default:
            result(FlutterError(code: "unsupported_store_environment", message: "This installation cannot use live purchases.", details: nil))
            return
          }
          result(["environment": environment, "signedAppTransaction": proof.jwsRepresentation])
        } catch {
          result(FlutterError(code: "store_account_unavailable", message: "Connect to the App Store and try again.", details: nil))
        }
      }
    case "getVersionInfo":
      result([
        "versionName": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
        "buildNumber": Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0,
      ])
    case "getAppStoreUpdateContext":
      Task { @MainActor in
        guard let storefront = await Storefront.current, storefront.countryCode.count == 3 else {
          result(nil)
          return
        }
        let alpha3 = storefront.countryCode
        let locale = NSLocale(localeIdentifier: NSLocale.canonicalLocaleIdentifier(from: "und_\(alpha3)"))
        guard let country = locale.object(forKey: .countryCode) as? String, country.count == 2 else {
          result(nil)
          return
        }
        result(["countryCode": country, "systemVersion": UIDevice.current.systemVersion])
      }
    case "openUrl":
      guard let value = arguments["url"] as? String,
            let url = URL(string: value),
            ["https", "http", "itms-apps", "mailto"].contains(url.scheme?.lowercased() ?? "") else {
        result(false)
        return
      }
      UIApplication.shared.open(url, options: [:]) { opened in result(opened) }
    case "shareText":
      guard let text = arguments["text"] as? String, !text.isEmpty,
            let controller = presentingController else {
        result(false)
        return
      }
      let share = UIActivityViewController(activityItems: [text], applicationActivities: nil)
      if let popover = share.popoverPresentationController {
        popover.sourceView = controller.view
        popover.sourceRect = CGRect(x: controller.view.bounds.midX, y: controller.view.bounds.midY, width: 0, height: 0)
        popover.permittedArrowDirections = []
      }
      controller.present(share, animated: true) { result(true) }
    case "requestInAppReview":
      if let scene = foregroundScene {
        AppStore.requestReview(in: scene)
      }
      result(nil)
    case "setAdsRuntimeAllowed":
      adPrivacy.setRuntimeAllowed(arguments["allowed"] as? Bool == true)
      result(adPrivacy.adsAllowed)
    case "showAdPrivacyOptions":
      result(adPrivacy.showOptions())
    case "prepareAdsPrivacy":
      guard foregroundScene != nil,
            ATTrackingManager.trackingAuthorizationStatus == .notDetermined else {
        result(nil)
        return
      }
      ATTrackingManager.requestTrackingAuthorization { _ in
        DispatchQueue.main.async { result(nil) }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func handleGameCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "isAuthenticated":
      result(GKLocalPlayer.local.isAuthenticated)
    case "signIn":
      authenticateGameCenter(result: result)
    case "submitScore":
      guard GKLocalPlayer.local.isAuthenticated,
            let identifier = arguments["id"] as? String,
            let score = arguments["score"] as? NSNumber,
            score.intValue > 0 else {
        result(false)
        return
      }
      GKLeaderboard.submitScore(score.intValue, context: 0, player: GKLocalPlayer.local,
                                leaderboardIDs: [identifier]) { error in
        DispatchQueue.main.async { result(error == nil) }
      }
    case "unlockAchievement":
      guard GKLocalPlayer.local.isAuthenticated,
            let identifier = arguments["id"] as? String else {
        result(false)
        return
      }
      let achievement = GKAchievement(identifier: identifier)
      achievement.percentComplete = 100
      achievement.showsCompletionBanner = true
      GKAchievement.report([achievement]) { error in
        DispatchQueue.main.async { result(error == nil) }
      }
    case "showLeaderboard":
      guard GKLocalPlayer.local.isAuthenticated, foregroundScene != nil else {
        result(false)
        return
      }
      GKAccessPoint.shared.parentWindow = foregroundScene?.windows.first(where: { $0.isKeyWindow })
      if #available(iOS 18.0, *), let identifier = arguments["id"] as? String {
        GKAccessPoint.shared.trigger(leaderboardID: identifier, playerScope: .global, timeScope: .allTime) {
          result(true)
        }
      } else {
        GKAccessPoint.shared.trigger(state: .leaderboards) { result(true) }
      }
    case "showAchievements":
      guard GKLocalPlayer.local.isAuthenticated, foregroundScene != nil else {
        result(false)
        return
      }
      GKAccessPoint.shared.parentWindow = foregroundScene?.windows.first(where: { $0.isKeyWindow })
      GKAccessPoint.shared.trigger(state: .achievements) { result(true) }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func authenticateGameCenter(result: @escaping FlutterResult) {
    if GKLocalPlayer.local.isAuthenticated {
      result(true)
      return
    }
    guard gameAuthenticationResult == nil else {
      result(false)
      return
    }
    gameAuthenticationResult = result
    GKLocalPlayer.local.authenticateHandler = { [weak self] controller, error in
      DispatchQueue.main.async {
        guard let self = self else { return }
        if let controller = controller, let presenter = self.presentingController {
          presenter.present(controller, animated: true)
          return
        }
        let completion = self.gameAuthenticationResult
        self.gameAuthenticationResult = nil
        completion?(error == nil && GKLocalPlayer.local.isAuthenticated)
      }
    }
  }
}

private extension AppDelegate {
  // Keep the device's existing audio session and the voice chat configuration.
  // The player schedules each repeat before the previous pass ends.
  func handleSoundtrack(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "play":
      guard let args = call.arguments as? [String: Any],
            let asset = args["asset"] as? String,
            asset.hasPrefix("assets/audio/music-"), asset.hasSuffix(".mp3"),
            !asset.contains(".."),
            let volume = args["volume"] as? NSNumber,
            let url = Bundle.main.url(
              forResource: FlutterDartProject.lookupKey(forAsset: asset), withExtension: nil
            ),
            let next = try? AVAudioPlayer(contentsOf: url) else {
        soundtrack?.stop()
        soundtrack = nil
        result(FlutterError(code: "unavailable", message: "Cannot load soundtrack", details: nil))
        return
      }
      next.numberOfLoops = -1
      next.volume = 0
      guard next.prepareToPlay(), next.play() else {
        soundtrack?.stop()
        soundtrack = nil
        result(FlutterError(code: "playback", message: "Cannot play soundtrack", details: nil))
        return
      }
      if let previous = soundtrack {
        previous.setVolume(0, fadeDuration: 0.18)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { previous.stop() }
      }
      next.setVolume(volume.floatValue, fadeDuration: 0.18)
      soundtrack = next
    case "pause":
      soundtrack?.pause()
    case "resume":
      guard soundtrack?.play() == true else {
        result(FlutterError(code: "resume", message: "Cannot resume soundtrack", details: nil))
        return
      }
    case "volume":
      if let volume = call.arguments as? NSNumber {
        soundtrack?.setVolume(volume.floatValue, fadeDuration: 0.12)
      }
    case "stop":
      soundtrack?.stop()
      soundtrack = nil
    default:
      result(FlutterMethodNotImplemented)
      return
    }
    result(nil)
  }
}
