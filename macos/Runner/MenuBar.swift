import Cocoa
import FlutterMacOS

/// KATCHI dans la barre des menus : raccourcis, etat, et application qui reste
/// ouverte quand sa fenetre est fermee.
final class MenuBar: NSObject, NSMenuDelegate {
  /// Lu par l'application et la fenetre au moment de fermer.
  private(set) static var isActive = false

  private let channel: FlutterMethodChannel
  private weak var window: NSWindow?
  private var item: NSStatusItem?
  private var receiving = false
  private var transfer: String?
  private var transferring = false
  private var activity: NSObjectProtocol?

  init(messenger: FlutterBinaryMessenger, window: NSWindow) {
    channel = FlutterMethodChannel(name: "katchi/menubar", binaryMessenger: messenger)
    self.window = window
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "update":
        self?.update(call.arguments as? [String: Any] ?? [:])
      case "showIfHidden":
        if self?.window?.isVisible == false { self?.showWindow() }
      default:
        return result(FlutterMethodNotImplemented)
      }
      result(nil)
    }
  }

  private func update(_ state: [String: Any]) {
    let enabled = state["enabled"] as? Bool ?? false
    receiving = state["receiving"] as? Bool ?? false
    transfer = state["transfer"] as? String
    transferring = transfer != nil
    MenuBar.isActive = enabled
    if enabled, item == nil {
      let created = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
      created.button?.image = NSImage(named: "BarreMenus")
      created.button?.toolTip = "KATCHI"
      created.button?.setAccessibilityLabel("KATCHI")
      let menu = NSMenu()
      menu.autoenablesItems = false
      menu.delegate = self
      created.menu = menu
      item = created
    } else if !enabled, let current = item {
      NSStatusBar.system.removeStatusItem(current)
      item = nil
      // Sans raccourci pour la retrouver, la fenetre doit rester visible.
      if window?.isVisible == false { showWindow() }
    }
    stayAwake(enabled && receiving)
  }

  /// Fenetre fermee, macOS ralentirait KATCHI et ses proches ne le
  /// trouveraient plus. La mise en veille du Mac reste permise.
  private func stayAwake(_ needed: Bool) {
    if needed, activity == nil {
      activity = ProcessInfo.processInfo.beginActivity(
        options: .userInitiatedAllowingIdleSystemSleep, reason: "Reception de fichiers")
    } else if !needed, let current = activity {
      ProcessInfo.processInfo.endActivity(current)
      activity = nil
    }
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    if let transfer {
      let line = NSMenuItem(title: transfer, action: #selector(run(_:)), keyEquivalent: "")
      line.target = self
      line.representedObject = "transfers"
      menu.addItem(line)
      menu.addItem(.separator())
    }
    add(menu, "Envoyer des fichiers…", "send")
    if receiving {
      add(menu, "Prêt à recevoir", "receive").state = .on
      add(menu, "Arrêter de recevoir", "stopReceiving").isEnabled = !transferring
    } else {
      add(menu, "Recevoir des fichiers", "receive")
    }
    menu.addItem(.separator())
    add(menu, "Transferts", "transfers")
    add(menu, "Ouvrir le dossier KATCHI", "folder")
    add(menu, "Réglages", "settings")
    menu.addItem(.separator())
    let open = NSMenuItem(title: "Ouvrir KATCHI", action: #selector(openWindow), keyEquivalent: "")
    open.target = self
    menu.addItem(open)
    let quit = NSMenuItem(title: "Quitter KATCHI", action: #selector(quit), keyEquivalent: "")
    quit.target = self
    menu.addItem(quit)
  }

  @discardableResult
  private func add(_ menu: NSMenu, _ title: String, _ action: String) -> NSMenuItem {
    let entry = NSMenuItem(title: title, action: #selector(run(_:)), keyEquivalent: "")
    entry.target = self
    entry.representedObject = action
    menu.addItem(entry)
    return entry
  }

  @objc private func run(_ sender: NSMenuItem) {
    guard let action = sender.representedObject as? String else { return }
    // Ces deux actions n'ont rien a montrer.
    if action != "folder" && action != "stopReceiving" { showWindow() }
    channel.invokeMethod("action", arguments: action)
  }

  @objc private func openWindow() { showWindow() }

  @objc private func quit() {
    // La question posee pendant un partage s'affiche dans la fenetre.
    if transferring { showWindow() }
    NSApp.terminate(nil)
  }

  func showWindow() {
    guard let window else { return }
    NSApp.activate(ignoringOtherApps: true)
    if window.isMiniaturized { window.deminiaturize(nil) }
    window.makeKeyAndOrderFront(nil)
  }
}
