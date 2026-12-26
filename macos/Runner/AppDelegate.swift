import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return !MenuBar.isActive
  }

  /// Fichiers donnes par « Ouvrir avec », ou deposes sur l'icone du Dock.
  /// Gardes jusqu'a ce que KATCHI les lise.
  private static var waiting: [String] = []
  private static var share: FlutterMethodChannel?

  static func registerShare(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "katchi/partage", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "take" else { return result(FlutterMethodNotImplemented) }
      result(waiting)
      waiting = []
    }
    share = channel
  }

  override func application(_ application: NSApplication, open urls: [URL]) {
    super.application(application, open: urls)
    let files = urls.filter { $0.isFileURL }.map { $0.path }
    if files.isEmpty { return }
    AppDelegate.waiting += files
    (mainFlutterWindow as? MainFlutterWindow)?.menuBar?.showWindow()
    AppDelegate.share?.invokeMethod("arrived", arguments: nil)
  }

  /// Icone du Dock touchee alors que la fenetre est fermee.
  override func applicationShouldHandleReopen(
    _ sender: NSApplication, hasVisibleWindows flag: Bool
  ) -> Bool {
    if !flag { (mainFlutterWindow as? MainFlutterWindow)?.menuBar?.showWindow() }
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
