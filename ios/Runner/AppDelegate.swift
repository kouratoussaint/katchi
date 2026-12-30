import Flutter
import QuickLook
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private var task = UIBackgroundTaskIdentifier.invalid

  /// iOS accorde quelques dizaines de secondes en arriere-plan, pas plus. Un
  /// transfert plus long s'interrompt, puis reprend au retour dans KATCHI.
  private func registerBackground(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "katchi/background", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "begin":
        self?.endTask()
        self?.task = UIApplication.shared.beginBackgroundTask(withName: "Transfert") {
          self?.endTask()
        }
      case "end":
        self?.endTask()
      default:
        break
      }
      result(nil)
    }
  }

  private func endTask() {
    guard task != .invalid else { return }
    UIApplication.shared.endBackgroundTask(task)
    task = .invalid
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerBackground(engineBridge.applicationRegistrar.messenger())
    PreviewChannel.register(engineBridge.applicationRegistrar.messenger())
    registerFiles(engineBridge.applicationRegistrar.messenger())
  }

  fileprivate var shown: URL?

  /// Apercu d'un fichier recu. Il propose aussi de l'ouvrir ailleurs.
  private func registerFiles(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "katchi/files", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "view", let path = call.arguments as? String else {
        return result(FlutterMethodNotImplemented)
      }
      self?.shown = URL(fileURLWithPath: path)
      let preview = QLPreviewController()
      preview.dataSource = self
      var top = UIApplication.shared.connectedScenes
        .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }
        .first
      while let next = top?.presentedViewController { top = next }
      top?.present(preview, animated: true)
      result(nil)
    }
  }
}

extension AppDelegate: QLPreviewControllerDataSource {
  func numberOfPreviewItems(in controller: QLPreviewController) -> Int {
    return shown == nil ? 0 : 1
  }

  func previewController(
    _ controller: QLPreviewController, previewItemAt index: Int
  ) -> QLPreviewItem {
    return shown! as NSURL
  }
}
