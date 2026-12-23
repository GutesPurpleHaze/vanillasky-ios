// „VanillaSky“ im Teilen-Menü: legt Foto, Link oder Text am PC ab. Der Assistent bekommt es, sobald die App offen ist.
import ImageIO
import Social
import UIKit
import UniformTypeIdentifiers

@objc(TeilenAnsicht)
final class TeilenAnsicht: SLComposeServiceViewController {
  override func viewDidLoad() {
    super.viewDidLoad()
    title = "Assistent"
    placeholder = "Was soll er damit tun?"
  }

  override func isContentValid() -> Bool { true }
  override func configurationItems() -> [Any]! { [] }

  override func didSelectPost() {
    let stuecke = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
    let frage = contentText ?? ""
    Task { @MainActor in
      do {
        var texte = [frage.trimmingCharacters(in: .whitespacesAndNewlines)], bilder: [String] = []
        for s in stuecke {
          if s.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            if bilder.count < 4, let b = Self.klein(try await Self.daten(s, .image)) { bilder.append(b) }
          } else if s.hasItemConformingToTypeIdentifier(UTType.url.identifier), let u = try await s.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL, u.scheme?.hasPrefix("http") == true { texte.append(u.absoluteString) }
          else if s.hasItemConformingToTypeIdentifier(UTType.plainText.identifier), let t = try await s.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String, !frage.contains(t) { texte.append(t) }
        }
        var r = try Stand.anfrage("/api/iphone/teilen")
        r.httpMethod = "POST"
        r.timeoutInterval = 40
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: ["text": texte.filter { !$0.isEmpty }.joined(separator: "\n"), "bilder": bilder])
        let (_, a) = try await URLSession.shared.data(for: r)
        guard (a as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        self.oeffneApp()
        self.extensionContext?.completeRequest(returningItems: nil)
      } catch {
        let h = UIAlertController(title: "Nicht gesendet", message: "Dein PC hat das nicht angenommen. Ist er an und Tailscale am iPhone eingeschaltet?", preferredStyle: .alert)
        h.addAction(UIAlertAction(title: "OK", style: .default) { _ in self.extensionContext?.cancelRequest(withError: error) })
        self.present(h, animated: true)
      }
    }
  }

  private static func daten(_ s: NSItemProvider, _ art: UTType) async throws -> Data {
    try await withCheckedThrowingContinuation { k in
      _ = s.loadDataRepresentation(forTypeIdentifier: art.identifier) { d, f in
        if let d { k.resume(returning: d) } else { k.resume(throwing: f ?? URLError(.cannotDecodeContentData)) }
      }
    }
  }

  /// Verkleinern, ohne das ganze Foto zu entpacken: Erweiterungen bekommen wenig Speicher.
  private static func klein(_ d: Data) -> String? {
    guard let q = CGImageSourceCreateWithData(d as CFData, nil), let b = CGImageSourceCreateThumbnailAtIndex(q, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 1600] as CFDictionary) else { return nil }
    return UIImage(cgImage: b).jpegData(compressionQuality: 0.8)?.base64EncodedString()
  }

  /// Klappt das nicht, liegt es 15 Minuten bereit, bis die App von Hand geöffnet wird.
  private func oeffneApp() {
    // Erweiterungen dürfen UIApplication nicht beim Namen nennen; in der Kette der Ansichten hängt sie trotzdem.
    let oeffne = NSSelectorFromString("openURL:options:completionHandler:")
    typealias Aufruf = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
    var r: UIResponder? = self
    while let x = r {
      if x.responds(to: oeffne) { return unsafeBitCast(x.method(for: oeffne), to: Aufruf.self)(x, oeffne, NSURL(string: "vanillasky://assistent")!, [:], nil) }
      r = x.next
    }
  }
}
