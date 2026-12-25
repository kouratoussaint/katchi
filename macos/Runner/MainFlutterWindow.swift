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

    super.awakeFromNib()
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
