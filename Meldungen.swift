// Hinweise, solange die App offen ist: Sie fragt das Büro und zeigt eine Mitteilung, auch mitten in einem Spiel. Ist die
// App zu, übernimmt ntfy; das Büro merkt am Ausbleiben der Bestätigung (seit=…), dass hier niemand mehr zuhört.
import UIKit
import UserNotifications
import WebKit

@MainActor
final class Meldungen {
  private var lauf: Task<Void, Never>?
  private static let netz: URLSession = {
    let k = URLSessionConfiguration.ephemeral
    k.httpShouldSetCookies = false
    k.timeoutIntervalForRequest = 40
    return URLSession(configuration: k)
  }()

  /// `sichtbar`: Das Büro ist gerade zu sehen und zeigt die Karte selbst.
  func start(sichtbar: @escaping @MainActor () -> Bool) {
    if lauf != nil { return }
    lauf = Task {
      _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
      var seit: Int?
      while !Task.isCancelled {
        do {
          let (id, text) = try await frage(seit)
          seit = id
          if let text, !sichtbar() { zeige(text) }
        } catch {
          // Nicht angemeldet oder PC aus: in Ruhe wieder versuchen.
          try? await Task.sleep(nanoseconds: 6_000_000_000)
        }
      }
    }
  }

  func stopp() {
    lauf?.cancel()
    lauf = nil
  }

  private func frage(_ seit: Int?) async throws -> (Int, String?) {
    let buero = Bereich.buero
    let kekse = await WKWebsiteDataStore.default().httpCookieStore.allCookies().filter { $0.domain == buero.host && $0.path == "/" }
    guard !kekse.isEmpty else { throw URLError(.userAuthenticationRequired) }
    var r = URLRequest(url: URL(string: "/api/meldungen" + (seit.map { "?seit=\($0)" } ?? ""), relativeTo: buero)!.absoluteURL)
    r.allHTTPHeaderFields = HTTPCookie.requestHeaderFields(with: kekse)
    let (daten, antwort) = try await Self.netz.data(for: r)
    guard (antwort as? HTTPURLResponse)?.statusCode == 200, let j = try JSONSerialization.jsonObject(with: daten) as? [String: Any], let id = j["id"] as? Int else { throw URLError(.badServerResponse) }
    return (id, j["text"] as? String)
  }

  private func zeige(_ text: String) {
    let i = UNMutableNotificationContent()
    i.title = "VanillaSky"
    i.body = text
    i.sound = .default
    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: i, trigger: nil))
  }
}
