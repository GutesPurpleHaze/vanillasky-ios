// Siri, Kurzbefehle, Aktionstaste und langes Drücken aufs Symbol; dazu die Dynamic Island und der Abruf im Hintergrund.
import ActivityKit
import AppIntents
import BackgroundTasks
import UIKit
import WidgetKit

struct PCSpiel: AppEntity, Codable {
  // Je eine Zeile: Apples Werkzeug für Siri versteht sonst die Namen nicht.
  let id: String
  let titel: String
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "PC-Spiel"
  static let defaultQuery = PCSpielSuche()
  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(titel)") }

  /// Die Liste vom letzten Öffnen der App: Kurzbefehle fragen auch bei gesperrtem iPhone danach.
  static var alle: [PCSpiel] {
    get { UserDefaults.standard.data(forKey: "pc-spiele").flatMap { try? JSONDecoder().decode([PCSpiel].self, from: $0) } ?? [] }
    set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "pc-spiele") }
  }
}

struct PCSpielSuche: EntityStringQuery {
  func entities(for ids: [String]) async throws -> [PCSpiel] { PCSpiel.alle.filter { ids.contains($0.id) } }
  func entities(matching text: String) async throws -> [PCSpiel] { PCSpiel.alle.filter { $0.titel.localizedCaseInsensitiveContains(text) } }
  func suggestedEntities() async throws -> [PCSpiel] { PCSpiel.alle }
}

struct StartePCSpiel: AppIntent {
  static let title: LocalizedStringResource = "PC-Spiel starten"
  static let description = IntentDescription("Startet ein Spiel auf deinem PC über Venus.")
  static let openAppWhenRun = true
  @Parameter(title: "Spiel") var spiel: PCSpiel

  @MainActor func perform() async throws -> some IntentResult {
    Wunsch.offen = .spiel(spiel.id)
    return .result()
  }
}

struct Kurzbefehle: AppShortcutsProvider {
  static let shortcutTileColor: ShortcutTileColor = .orange
  static var appShortcuts: [AppShortcut] {
    AppShortcut(intent: OeffneBereich(.buero), phrases: ["Öffne mein Büro in \(.applicationName)", "\(.applicationName) Büro"], shortTitle: "Büro", systemImageName: "building.2")
    AppShortcut(intent: OeffneBereich(.assistent), phrases: ["Öffne den Assistenten in \(.applicationName)", "\(.applicationName) Assistent"], shortTitle: "Assistent", systemImageName: "bubble.left.and.text.bubble.right")
    AppShortcut(intent: OeffneBereich(.spiele), phrases: ["Öffne die Spiele in \(.applicationName)", "\(.applicationName) Spiele"], shortTitle: "Spiele", systemImageName: "gamecontroller")
    AppShortcut(intent: StartePCSpiel(), phrases: ["Starte \(\.$spiel) mit \(.applicationName)", "Starte ein PC-Spiel mit \(.applicationName)"], shortTitle: "PC-Spiel starten", systemImageName: "play.desktopcomputer")
  }
}

extension Wunsch {
  /// vanillasky://assistent und Symbole beim langen Drücken: nur feste Wörter, sonst das Büro.
  static func aus(_ wort: String?) -> Wunsch {
    if let w = wort, w.hasPrefix("spiel."), let s = PCSpiel.alle.first(where: { $0.id == w.dropFirst(6) }) { return .spiel(s.id) }
    return .bereich(BereichWahl(rawValue: wort ?? "")?.nummer ?? 0)
  }
}

@MainActor
final class Insel {
  static let shared = Insel()
  static let abruf = "de.vanillasky.stand"
  private var lauf: Task<Void, Never>?

  /// Solange die App offen ist und noch kurz danach. Weiter lässt iOS Apps ohne Entwicklerkonto nicht.
  func start() {
    lauf?.cancel()
    lauf = Task {
      while !Task.isCancelled {
        await frische()
        try? await Task.sleep(nanoseconds: 15_000_000_000)
      }
    }
  }

  func verlassen() {
    WidgetCenter.shared.reloadAllTimelines()
    plane()
    var id = UIBackgroundTaskIdentifier.invalid
    let ende = { [weak self] in
      self?.lauf?.cancel()
      if id != .invalid { UIApplication.shared.endBackgroundTask(id) }
      id = .invalid
    }
    id = UIApplication.shared.beginBackgroundTask { ende() }
    Task {
      try? await Task.sleep(nanoseconds: 25_000_000_000)
      if UIApplication.shared.applicationState == .background { ende() } else if id != .invalid { UIApplication.shared.endBackgroundTask(id) }
    }
  }

  func plane() {
    let r = BGAppRefreshTaskRequest(identifier: Self.abruf)
    r.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
    try? BGTaskScheduler.shared.submit(r)
  }

  func frische() async {
    guard let s = try? await Stand.hole() else { return }
    let laufende = Activity<BueroAktivitaet>.activities
    if s.braucht.isEmpty && s.arbeiten == 0 {
      for a in laufende { await a.end(nil, dismissalPolicy: .immediate) }
      return
    }
    // Nach drei Minuten ohne neuen Stand zeigt die Anzeige, von wann sie ist.
    let inhalt = ActivityContent(state: BueroAktivitaet.ContentState(stand: s, um: Date()), staleDate: Date(timeIntervalSinceNow: 180))
    if let a = laufende.first { await a.update(inhalt) } else if ActivityAuthorizationInfo().areActivitiesEnabled, UIApplication.shared.applicationState == .active {
      _ = try? Activity.request(attributes: BueroAktivitaet(), content: inhalt)
    }
  }
}
