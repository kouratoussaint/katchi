import Foundation
import ImageIO
import QuickLookThumbnailing

#if os(macOS)
  import FlutterMacOS
#else
  import Flutter
#endif

/// Apercu d'un fichier, prepare par le systeme comme dans le Finder ou dans
/// Fichiers. Partage entre le Mac et l'iPhone.
enum PreviewChannel {
  static func register(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "katchi/previews", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "preview", let arguments = call.arguments as? [String: Any],
        let path = arguments["source"] as? String, let size = arguments["size"] as? Int
      else { return result(FlutterMethodNotImplemented) }
      let request = QLThumbnailGenerator.Request(
        fileAt: URL(fileURLWithPath: path), size: CGSize(width: size, height: size), scale: 1,
        // Jamais l'icone du type : KATCHI a la sienne.
        representationTypes: .thumbnail)
      QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { preview, _ in
        let bytes = preview.flatMap { jpeg($0.cgImage) }
        DispatchQueue.main.async {
          result(bytes.map { FlutterStandardTypedData(bytes: $0) })
        }
      }
    }
  }

  /// Sur fond blanc : une page peut etre transparente.
  private static func jpeg(_ image: CGImage) -> Data? {
    let area = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    guard
      let context = CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { return nil }
    context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
    context.fill(area)
    context.draw(image, in: area)
    let data = NSMutableData()
    guard let flat = context.makeImage(),
      let file = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil)
    else { return nil }
    let quality = [kCGImageDestinationLossyCompressionQuality: 0.84] as CFDictionary
    CGImageDestinationAddImage(file, flat, quality)
    return CGImageDestinationFinalize(file) ? data as Data : nil
  }
}
