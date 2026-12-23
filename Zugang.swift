// Ein Schlüssel für die ganze App: Er liegt in der Secure Enclave des iPhones und unterschreibt nur nach Face ID. Damit
// meldet sich die App beim Assistenten an und zeigt dessen Ausweis im Büro vor. Safari-Passkeys darf eine selbst
// installierte App nicht benutzen, deshalb ein eigener. Die Prüfung am PC ist dieselbe wie bei einem Passkey (ES256).
import CryptoKit
import Foundation
import LocalAuthentication
import Security

extension Data {
  var b64url: String { base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
}

/// Was unterschrieben wird, getrennt vom Schlüssel, damit es sich ohne iPhone prüfen lässt.
enum Passkey {
  static func browserdaten(_ art: String, frage: String, herkunft: String) -> Data {
    // Feste Reihenfolge und nur Zeichen, die in JSON nichts bedeuten: base64url und eine https-Adresse.
    Data("{\"type\":\"webauthn.\(art)\",\"challenge\":\"\(frage)\",\"origin\":\"\(herkunft)\",\"crossOrigin\":false}".utf8)
  }

  /// Prüfwert des Hostnamens, „anwesend und bestätigt“, Zähler 0 wie bei Apple.
  static func geraetedaten(host: String) -> Data { Data(SHA256.hash(data: Data(host.utf8))) + Data([0b101, 0, 0, 0, 0]) }

  static func nachricht(_ geraet: Data, _ daten: Data) -> Data { geraet + Data(SHA256.hash(data: daten)) }

  /// Öffentlicher P-256-Schlüssel als SPKI: fester Vorspann vor dem unkomprimierten Punkt.
  static func spki(_ punkt: Data) -> Data {
    Data([0x30, 0x59, 0x30, 0x13, 0x06, 0x07, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x02, 0x01, 0x06, 0x08, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x03, 0x01, 0x07, 0x03, 0x42, 0x00]) + punkt
  }
}

struct Meldung: LocalizedError {
  let text: String
  var errorDescription: String? { text }
}

@MainActor
final class Zugang {
  static let shared = Zugang()
  private let marke = Data("de.vanillasky.schluessel".utf8)
  /// Nach Face ID gilt dieselbe Bestätigung für alle Unterschriften, bis die App sich sperrt.
  private var bestaetigt: LAContext?

  /// Kennung des Schlüssels; steht erst nach dem Einrichten am PC, vorher gilt er nicht.
  private(set) var kennung: String? {
    get { UserDefaults.standard.string(forKey: "schluessel-kennung") }
    set { UserDefaults.standard.set(newValue, forKey: "schluessel-kennung") }
  }

  var eingerichtet: Bool { kennung != nil && schluessel(nil) != nil }
  var offen: Bool { bestaetigt != nil }

  func sperren() {
    bestaetigt?.invalidate()
    bestaetigt = nil
  }

  func entsperren() async throws {
    if offen { return }
    let k = LAContext()
    k.localizedFallbackTitle = "Gerätecode"
    guard try await k.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Damit öffnest du dein Büro und den Assistenten.") else { throw Meldung(text: "Nicht bestätigt.") }
    bestaetigt = k
  }

  private func schluessel(_ k: LAContext?) -> SecKey? {
    var frage: [CFString: Any] = [kSecClass: kSecClassKey, kSecAttrApplicationTag: marke, kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecReturnRef: true]
    if let k { frage[kSecUseAuthenticationContext] = k }
    var fund: CFTypeRef?
    return SecItemCopyMatching(frage as CFDictionary, &fund) == errSecSuccess ? (fund as! SecKey) : nil
  }

  private func neuerSchluessel() throws -> SecKey {
    SecItemDelete([kSecClass: kSecClassKey, kSecAttrApplicationTag: marke] as CFDictionary)
    kennung = nil
    var fehler: Unmanaged<CFError>?
    // Nur auf diesem Gerät, nur mit Gerätecode, jede Nutzung bestätigt.
    guard let regel = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, [.privateKeyUsage, .userPresence], &fehler) else { throw fehler!.takeRetainedValue() }
    let art: [CFString: Any] = [
      kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits: 256, kSecAttrTokenID: kSecAttrTokenIDSecureEnclave,
      kSecPrivateKeyAttrs: [kSecAttrIsPermanent: true, kSecAttrApplicationTag: marke, kSecAttrAccessControl: regel] as [CFString: Any],
    ]
    guard let s = SecKeyCreateRandomKey(art as CFDictionary, &fehler) else { throw fehler!.takeRetainedValue() }
    return s
  }

  // ---- PC ----

  private func hole(_ basis: URL, _ pfad: String, _ body: [String: String] = [:], ausweis: String? = nil) async throws -> [String: Any] {
    var r = URLRequest(url: URL(string: "/" + pfad, relativeTo: basis)!.absoluteURL, timeoutInterval: 12)
    r.httpMethod = "POST"
    r.setValue("application/json", forHTTPHeaderField: "Content-Type")
    if let ausweis { r.setValue("Bearer \(ausweis)", forHTTPHeaderField: "Authorization") }
    r.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (daten, antwort) = try await Self.netz.data(for: r)
    let j = (try? JSONSerialization.jsonObject(with: daten)) as? [String: Any] ?? [:]
    guard let h = antwort as? HTTPURLResponse, h.statusCode == 200 else { throw Meldung(text: j["error"] as? String ?? "Der PC hat nicht geantwortet.") }
    var ergebnis = j
    if let kopf = h.allHeaderFields as? [String: String], let url = h.url { ergebnis["kekse"] = HTTPCookie.cookies(withResponseHeaderFields: kopf, for: url) }
    return ergebnis
  }
  // Ohne eigenen Speicher: Ausweise und Sitzungen sollen nirgends liegen bleiben.
  private static let netz = URLSession(configuration: .ephemeral)

  /// Einmal: QR-Code aus Wurzelwerk scannen, Schlüssel anlegen und am PC eintragen.
  func einrichten(code: String, assistent: URL) async throws {
    try await entsperren()
    let v = try await hole(assistent, "api/fern/passkey/vorbereiten", ausweis: code)
    guard let frage = v["frage"] as? String, frage.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil else { throw Meldung(text: "Der PC hat unerwartet geantwortet.") }
    let s = try neuerSchluessel()
    guard let offen = SecKeyCopyPublicKey(s), let punkt = SecKeyCopyExternalRepresentation(offen, nil) as Data? else { throw Meldung(text: "Der Schlüssel ließ sich nicht anlegen.") }
    let id = Data((0..<32).map { _ in UInt8.random(in: 0...255) }).b64url
    let daten = Passkey.browserdaten("create", frage: frage, herkunft: assistent.herkunft)
    let a = try await hole(assistent, "api/fern/passkey/anlegen", ["id": id, "daten": daten.b64url, "schluessel": Passkey.spki(punkt).b64url], ausweis: code)
    kennung = id
    if let ausweis = a["schluessel"] as? String { _ = try? await hole(assistent, "api/fern/abmelden", ausweis: ausweis) }
  }

  /// Unterschreibt eine Frage des Assistenten.
  func antwort(frage: String, assistent: URL) async throws -> [String: String] {
    guard let kennung, frage.range(of: "^[A-Za-z0-9_-]{16,200}$", options: .regularExpression) != nil else { throw Meldung(text: "Face ID ist in der App noch nicht eingerichtet.") }
    try await entsperren()
    guard let s = schluessel(bestaetigt) else { throw Meldung(text: "Der Schlüssel fehlt. Richte Face ID neu ein.") }
    let daten = Passkey.browserdaten("get", frage: frage, herkunft: assistent.herkunft)
    let geraet = Passkey.geraetedaten(host: assistent.host!)
    var fehler: Unmanaged<CFError>?
    guard let u = SecKeyCreateSignature(s, .ecdsaSignatureMessageX962SHA256, Passkey.nachricht(geraet, daten) as CFData, &fehler) as Data? else { throw fehler!.takeRetainedValue() }
    return ["id": kennung, "daten": daten.b64url, "geraet": geraet.b64url, "unterschrift": u.b64url]
  }

  /// Sitzung fürs Büro: beim Assistenten anmelden, den Ausweis im Büro vorzeigen.
  func bueroSitzung(assistent: URL, buero: URL) async throws -> [HTTPCookie] {
    guard let frage = try await hole(assistent, "api/fern/passkey/frage")["frage"] as? String else { throw Meldung(text: "Der PC hat unerwartet geantwortet.") }
    guard let ausweis = try await hole(assistent, "api/fern/passkey/anmelden", antwort(frage: frage, assistent: assistent))["schluessel"] as? String else { throw Meldung(text: "Der PC hat unerwartet geantwortet.") }
    return try await hole(buero, "api/remote/wurzelwerk", ausweis: ausweis)["kekse"] as? [HTTPCookie] ?? []
  }
}

extension URL {
  /// Wie der Browser sie schreibt: https://name:port
  var herkunft: String { "https://\(host!)" + (port.map { ":\($0)" } ?? "") }
}
