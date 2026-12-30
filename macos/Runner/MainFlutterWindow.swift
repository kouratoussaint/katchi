import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  // Même valeur que WindowScale.designSize (lib/app/window_scale.dart).
  private static let designSize = NSSize(width: 1120, height: 740)

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    self.contentMinSize = NSSize(width: 896, height: 592)
    self.setContentSize(Self.sizeFitting(self))
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerBackground(flutterViewController.engine.binaryMessenger)
    PreviewChannel.register(flutterViewController.engine.binaryMessenger)
    AppDelegate.registerShare(flutterViewController.engine.binaryMessenger)
    wifi = WifiChannel(messenger: flutterViewController.engine.binaryMessenger)
    menuBar = MenuBar(messenger: flutterViewController.engine.binaryMessenger, window: self)
    isReleasedWhenClosed = false

    super.awakeFromNib()
  }

  private(set) var menuBar: MenuBar?
  private var wifi: WifiChannel?
  private var activity: NSObjectProtocol?

  /// Pendant un transfert, macOS ne doit ni ralentir KATCHI derriere une autre
  /// fenetre (App Nap), ni mettre le Mac en veille.
  private func registerBackground(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "katchi/background", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "begin":
        self?.endActivity()
        self?.activity = ProcessInfo.processInfo.beginActivity(
          options: [.userInitiated, .idleSystemSleepDisabled], reason: "Transfert de fichiers")
      case "end":
        self?.endActivity()
      default:
        break
      }
      result(nil)
    }
  }

  private func endActivity() {
    if let activity { ProcessInfo.processInfo.endActivity(activity) }
    activity = nil
  }

  /// Avec KATCHI dans la barre des menus, fermer la fenetre la cache seulement.
  /// Sinon, fermer la seule fenetre quitte KATCHI : passer par la sortie normale laisse
  /// l'application demander confirmation pendant un transfert.
  override func performClose(_ sender: Any?) {
    if MenuBar.isActive {
      orderOut(sender)
    } else {
      NSApp.terminate(sender)
    }
  }

  /// Taille de depart, reduite en gardant ses proportions si l'ecran est petit.
  private static func sizeFitting(_ window: NSWindow) -> NSSize {
    guard let screen = window.screen ?? NSScreen.main else { return designSize }
    let available = window.contentRect(forFrameRect: screen.visibleFrame).size
    let factor = min(
      1, available.width / designSize.width, available.height / designSize.height)
    return NSSize(
      width: max(896, designSize.width * factor),
      height: max(592, designSize.height * factor))
  }
}
