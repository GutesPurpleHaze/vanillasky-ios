// Gehört zur App und zum Widget: was das Büro ohne Face ID verrät (nur Namen und Prozente) und die Kurzbefehle.
import ActivityKit
import AppIntents
import Foundation

struct Stand: Codable, Hashable {
  struct Konto: Codable, Hashable, Identifiable {
    let kurz: String, name: String, farbe: String
    let prozent: Int
    let bis: Double?
    let alt: Bool
    var id: String { kurz }
  }
  var braucht: [String]
  var arbeiten: Int
  var konten: [Konto]

  var kurztext: String {
    if braucht.count == 1 { return "\(braucht[0]) wartet auf dich" }
    if braucht.count > 1 { return "\(braucht.count) warten auf dich" }
    return arbeiten == 0 ? "Alles ruhig" : arbeiten == 1 ? "1 arbeitet" : "\(arbeiten) arbeiten"
  }

  static let beispiel = Stand(braucht: ["Claude 3"], arbeiten: 4, konten: [
    .init(kurz: "A", name: "Claude Code", farbe: "#f28c3a", prozent: 59, bis: nil, alt: false), .init(kurz: "1", name: "Codex 1", farbe: "#4aa3e8", prozent: 80, bis: nil, alt: false), .init(kurz: "M", name: "Muse", farbe: "#e8c43a", prozent: 95, bis: nil, alt: true),
  ])

  /// Mit dem Schlüssel aus der Info.plist; er kann nur das hier lesen und etwas zum Teilen ablegen.
  static func anfrage(_ pfad: String) throws -> URLRequest {
    guard let basis = (Bundle.main.object(forInfoDictionaryKey: "Buero") as? String).flatMap(URL.init), let schluessel = Bundle.main.object(forInfoDictionaryKey: "Schluessel") as? String, let ziel = URL(string: pfad, relativeTo: basis) else { throw URLError(.badURL) }
    var r = URLRequest(url: ziel.absoluteURL, timeoutInterval: 12)
    r.setValue("Bearer \(schluessel)", forHTTPHeaderField: "Authorization")
    return r
  }

  static func hole() async throws -> Stand {
    let (daten, antwort) = try await URLSession.shared.data(for: anfrage("/api/iphone/stand"))
    guard (antwort as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    return try JSONDecoder().decode(Stand.self, from: daten)
  }
}

struct BueroAktivitaet: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    var stand: Stand
    var um: Date
  }
}

/// Was die App tun soll, sobald sie offen und entsperrt ist.
enum Wunsch: Equatable {
  case bereich(Int)
  case spiel(String)

  @MainActor static var offen: Wunsch? { didSet { if offen != nil { NotificationCenter.default.post(name: neu, object: nil) } } }
  static let neu = Notification.Name("VanillaSkyWunsch")
}

enum BereichWahl: String, AppEnum {
  case buero, assistent, spiele
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Bereich"
  static let caseDisplayRepresentations: [BereichWahl: DisplayRepresentation] = [.buero: "Büro", .assistent: "Assistent", .spiele: "Spiele"]
  var nummer: Int { self == .buero ? 0 : self == .assistent ? 1 : 2 }
}

struct OeffneBereich: AppIntent {
  static let title: LocalizedStringResource = "Bereich öffnen"
  static let description = IntentDescription("Öffnet Büro, Assistent oder Spiele in VanillaSky.")
  static let openAppWhenRun = true
  @Parameter(title: "Bereich", default: .buero) var bereich: BereichWahl

  init() {}
  init(_ b: BereichWahl) { bereich = b }

  @MainActor func perform() async throws -> some IntentResult {
    Wunsch.offen = .bereich(bereich.nummer)
    return .result()
  }
}
