import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private static var inviteChannel: FlutterMethodChannel?
  private static var pendingInvite: String?

  static func installRoomLinks(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "ludo_rush/invites", binaryMessenger: messenger)
    inviteChannel = channel
    channel.setMethodCallHandler { call, result in
      guard call.method == "takeInvite" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let invite = pendingInvite
      pendingInvite = nil
      result(invite)
    }
  }

  private func receiveInvite(_ contexts: Set<UIOpenURLContext>) {
    guard let url = contexts.first(where: { $0.url.scheme == "ludocheer" })?.url else { return }
    Self.pendingInvite = url.absoluteString
    Self.inviteChannel?.invokeMethod("inviteAvailable", arguments: nil)
  }

  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    receiveInvite(connectionOptions.urlContexts)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    receiveInvite(URLContexts)
  }
}
