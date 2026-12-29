import CoreLocation
import CoreWLAN
import FlutterMacOS

/// Cherche le Wi-Fi cree par un telephone et le rejoint. macOS cache le nom des
/// reseaux tant que la personne n'a pas donne l'accord « position » ; la
/// position elle-meme n'est jamais demandee.
final class WifiChannel: NSObject, CLLocationManagerDelegate {
  private let location = CLLocationManager()
  /// Chercher et rejoindre bloquent plusieurs secondes.
  private let queue = DispatchQueue(label: "katchi.wifi")
  private var asking: FlutterResult?

  init(messenger: FlutterBinaryMessenger) {
    super.init()
    let channel = FlutterMethodChannel(name: "katchi/wifi", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      switch call.method {
      case "canHost":
        result(false)
      case "stopHosting":
        result(nil)
      case "canJoin":
        self.reply(result) { CWWiFiClient.shared().interface() != nil }
      case "sight":
        self.sight(result)
      case "askSight":
        self.ask(result)
      case "scan":
        self.reply(result) { try Self.names() }
      case "join":
        let arguments = call.arguments as? [String: String] ?? [:]
        let ssid = arguments["ssid"] ?? ""
        let passphrase = arguments["passphrase"] ?? ""
        self.reply(result) {
          try Self.join(ssid, passphrase)
          return nil
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private struct Problem: Error {
    let code: String
    let detail: String?
  }

  private func reply(_ result: @escaping FlutterResult, _ work: @escaping () throws -> Any?) {
    queue.async {
      let answer: Any?
      do {
        answer = try work()
      } catch let problem as Problem {
        answer = FlutterError(code: problem.code, message: problem.detail, details: nil)
      } catch {
        NSLog("KATCHI Wi-Fi : %@", String(describing: error))
        answer = FlutterError(code: "refused", message: error.localizedDescription, details: nil)
      }
      DispatchQueue.main.async { result(answer) }
    }
  }

  private var status: CLAuthorizationStatus {
    if #available(macOS 11.0, *) { return location.authorizationStatus }
    return CLLocationManager.authorizationStatus()
  }

  private func sight(_ result: @escaping FlutterResult) {
    let status = self.status
    reply(result) {
      guard let card = CWWiFiClient.shared().interface() else { return "unsupported" }
      if !card.powerOn() { return "off" }
      // Position eteinte pour tout le Mac.
      if !CLLocationManager.locationServicesEnabled() { return "denied" }
      switch status {
      case .notDetermined: return "ask"
      case .restricted, .denied: return "denied"
      default: return "ready"
      }
    }
  }

  private func ask(_ result: @escaping FlutterResult) {
    guard status == .notDetermined else { return sight(result) }
    asking?("ask")
    asking = result
    location.delegate = self
    location.requestWhenInUseAuthorization()
  }

  private func answered() {
    guard status != .notDetermined, let result = asking else { return }
    asking = nil
    sight(result)
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { answered() }

  func locationManager(
    _ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus
  ) { answered() }

  private static func scan(_ name: String?) throws -> Set<CWNetwork> {
    guard let card = CWWiFiClient.shared().interface() else {
      throw Problem(code: "unsupported", detail: nil)
    }
    return try card.scanForNetworks(withName: name)
  }

  /// Juste apres l'accord, macOS cache parfois encore tous les noms.
  private static func names() throws -> [String] {
    for _ in 0..<3 {
      let networks = try scan(nil)
      let names = networks.compactMap { $0.ssid }
      if !names.isEmpty || networks.isEmpty { return names }
      Thread.sleep(forTimeInterval: 1)
    }
    throw Problem(code: "permission", detail: "noms caches")
  }

  private static func join(_ ssid: String, _ passphrase: String) throws {
    // Une recherche peut manquer un reseau pourtant present.
    for _ in 0..<3 {
      if let network = try scan(ssid).first(where: { $0.ssid == ssid }) {
        try CWWiFiClient.shared().interface()!.associate(to: network, password: passphrase)
        return
      }
      Thread.sleep(forTimeInterval: 1)
    }
    throw Problem(code: "notFound", detail: nil)
  }
}
