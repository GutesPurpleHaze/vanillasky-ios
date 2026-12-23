// VanillaSky fürs iPhone: mehrere Bereiche (Info.plist, „Bereiche“), jeder zeigt eine Webseite im Vollbild. Alles andere
// machen die Seiten selbst, deshalb muss die App bei Änderungen daran nicht neu gebaut werden. Gebaut ohne Xcode-Projekt (.github/workflows/ios.yml).
import UIKit
import AVFoundation
import UserNotifications
import VisionKit
import WebKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
  func application(_ app: UIApplication, configurationForConnecting s: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
    let c = UISceneConfiguration(name: nil, sessionRole: s.role)
    c.delegateClass = SceneDelegate.self
    return c
  }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?

  func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
    guard let scene = scene as? UIWindowScene else { return }
    window = UIWindow(windowScene: scene)
    window?.rootViewController = Leiste()
    window?.makeKeyAndVisible()
  }

  private var leiste: Leiste? { window?.rootViewController as? Leiste }

  // vanillasky:// (Tipp auf eine Mitteilung) holt nur das Büro nach vorn; aus der Adresse wird nichts übernommen.
  func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) { leiste?.zeige(0) }

  func sceneDidEnterBackground(_ scene: UIScene) { leiste?.verlassen() }
  func sceneWillEnterForeground(_ scene: UIScene) { leiste?.zurueck() }
  func sceneDidBecomeActive(_ scene: UIScene) { leiste?.entsperreWennNoetig() }
}

private let grund = UIColor(red: 0x0D / 255, green: 0x0A / 255, blue: 0x09 / 255, alpha: 1)
private let gold = UIColor(red: 0xE9 / 255, green: 0xB8 / 255, blue: 0x66 / 255, alpha: 1)

struct Bereich {
  let titel: String, symbol: String, adresse: URL, hinweis: String
  /// Spiele nutzen im Querformat den ganzen Bildschirm.
  let spiel: Bool
  /// Zeigt der Bereich, wenn der PC nicht antwortet.
  let reserve: URL?

  static let alle: [Bereich] = (Bundle.main.object(forInfoDictionaryKey: "Bereiche") as! [[String: Any]]).map {
    Bereich(titel: $0["Titel"] as! String, symbol: $0["Symbol"] as! String, adresse: URL(string: $0["Adresse"] as! String)!,
            hinweis: $0["Hinweis"] as! String, spiel: $0["Spiel"] as? Bool ?? false, reserve: ($0["Reserve"] as? String).flatMap { URL(string: $0) })
  }
  static var buero: URL { alle[0].adresse }
  static var assistent: URL { alle[1].adresse }
  /// Nur diese Rechner öffnet die App selbst: der PC (alle Bereiche) und die Reserve.
  static let rechner = Set(alle.flatMap { [$0.adresse.host, $0.reserve?.host] }.compactMap { $0 })
}

final class Leiste: UITabBarController, UITabBarControllerDelegate, DataScannerViewControllerDelegate, UNUserNotificationCenterDelegate {
  private let meldungen = Meldungen()
  private let sperre = UIView()
  private let sperrText = UILabel()
  private let sperrKnopf = UIButton(configuration: .filled())
  private let spaeter = UIButton(configuration: .plain())
  private var seit: Date?
  private var laeuft = false
  private var einrichten: Bool { !Zugang.shared.eingerichtet }

  override var childForStatusBarStyle: UIViewController? { selectedViewController }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = grund
    overrideUserInterfaceStyle = .dark
    tabBar.tintColor = gold
    let aussehen = UITabBarAppearance()
    aussehen.configureWithOpaqueBackground()
    aussehen.backgroundColor = grund
    tabBar.standardAppearance = aussehen
    tabBar.scrollEdgeAppearance = aussehen
    viewControllers = Bereich.alle.enumerated().map { i, b in
      let s = Seite(b)
      s.tabBarItem = UITabBarItem(title: b.titel, image: UIImage(systemName: b.symbol), tag: i)
      return s
    }
    delegate = self
    UNUserNotificationCenter.current().delegate = self
    // Für die Prüfung im Simulator: -bereich 2, -ohnesperre 1
    selectedIndex = min(UserDefaults.standard.integer(forKey: "bereich"), Bereich.alle.count - 1)
    baueSperre()
    sperre.isHidden = UserDefaults.standard.bool(forKey: "ohnesperre")
  }

  // Noch einmal auf den gewählten Bereich tippen führt an seinen Anfang, etwa aus einem Spiel zurück zur Übersicht.
  func tabBarController(_ t: UITabBarController, shouldSelect v: UIViewController) -> Bool {
    if v === selectedViewController { (v as? Seite)?.laden() }
    return true
  }

  func zeige(_ i: Int) {
    selectedIndex = i
    (selectedViewController as? Seite)?.wiederDa()
  }

  // ---- Sperre: ein Face ID für alle Bereiche ----

  private func baueSperre() {
    sperre.backgroundColor = grund
    let titel = UILabel()
    titel.text = "VanillaSky"
    titel.font = .preferredFont(forTextStyle: .largeTitle)
    titel.textColor = gold
    sperrText.font = .preferredFont(forTextStyle: .body)
    sperrText.textColor = UIColor(red: 0xF1 / 255, green: 0xEB / 255, blue: 0xE3 / 255, alpha: 1)
    for l in [titel, sperrText] { l.numberOfLines = 0; l.textAlignment = .center; l.adjustsFontForContentSizeCategory = true }
    sperrKnopf.configuration?.baseBackgroundColor = gold
    sperrKnopf.configuration?.baseForegroundColor = grund
    sperrKnopf.configuration?.buttonSize = .large
    sperrKnopf.addTarget(self, action: #selector(sperreGetippt), for: .touchUpInside)
    spaeter.configuration?.title = "Später"
    spaeter.configuration?.baseForegroundColor = gold
    spaeter.addTarget(self, action: #selector(aufdecken), for: .touchUpInside)
    let stapel = UIStackView(arrangedSubviews: [titel, sperrText, sperrKnopf, spaeter])
    stapel.axis = .vertical
    stapel.spacing = 20
    stapel.translatesAutoresizingMaskIntoConstraints = false
    sperre.addSubview(stapel)
    sperre.frame = view.bounds
    sperre.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    sperre.accessibilityViewIsModal = true
    view.addSubview(sperre)
    NSLayoutConstraint.activate([
      stapel.centerYAnchor.constraint(equalTo: sperre.centerYAnchor),
      stapel.leadingAnchor.constraint(equalTo: sperre.safeAreaLayoutGuide.leadingAnchor, constant: 28),
      stapel.trailingAnchor.constraint(equalTo: sperre.safeAreaLayoutGuide.trailingAnchor, constant: -28),
    ])
    beschrifte()
  }

  private func beschrifte(_ fehler: String? = nil) {
    sperrText.text = fehler ?? (einrichten ? "Richte einmal Face ID ein. Danach bist du damit im Büro und beim Assistenten angemeldet.\n\nÖffne am PC Wurzelwerk › Einstellungen › Handy › „Assistent am Handy“ und scanne den QR-Code dort." : "")
    sperrKnopf.configuration?.title = einrichten ? "QR-Code scannen" : "Mit Face ID öffnen"
    spaeter.isHidden = !einrichten
  }

  @objc private func aufdecken() { sperre.isHidden = true }

  private func zu() {
    beschrifte()
    view.bringSubviewToFront(sperre)
    sperre.isHidden = false
  }

  func verlassen() {
    seit = Date()
    meldungen.stopp()
    // Verdeckt auch das Bild in der App-Übersicht.
    if !einrichten { zu() }
  }

  func zurueck() {
    if einrichten { (selectedViewController as? Seite)?.wiederDa(); return }
    // Dieselbe Frist wie beim Assistenten.
    if let seit, Date().timeIntervalSince(seit) < 60, Zugang.shared.offen { fertig() } else { Zugang.shared.sperren() }
  }

  func entsperreWennNoetig() { if !sperre.isHidden, !einrichten, presentedViewController == nil { oeffne() } }

  @objc private func sperreGetippt() { if einrichten { scanne() } else { oeffne() } }

  private func oeffne() {
    if laeuft { return }
    laeuft = true
    Task {
      do {
        try await Zugang.shared.entsperren()
        fertig()
      } catch { beschrifte() }
      laeuft = false
    }
  }

  private func fertig() {
    aufdecken()
    viewControllers?.forEach { ($0 as? Seite)?.entsperrt() }
    meldungen.start { [weak self] in self?.selectedIndex == 0 && self?.sperre.isHidden == true }
  }

  // Auch bei offener App zeigen; ein Tipp führt ins Büro.
  nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler fertig: @escaping (UNNotificationPresentationOptions) -> Void) { fertig([.banner, .sound]) }

  nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler fertig: @escaping () -> Void) {
    Task { @MainActor in self.zeige(0) }
    fertig()
  }

  private func scanne() {
    guard DataScannerViewController.isSupported else { return beschrifte("Dieses Gerät kann den QR-Code nicht scannen.") }
    guard DataScannerViewController.isAvailable else {
      Task {
        if await AVCaptureDevice.requestAccess(for: .video) { scanne() } else { beschrifte("Erlaube VanillaSky die Kamera: Einstellungen › Apps › VanillaSky.") }
      }
      return
    }
    let s = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], isHighlightingEnabled: true)
    s.delegate = self
    present(s, animated: true) { try? s.startScanning() }
  }

  func dataScanner(_ s: DataScannerViewController, didAdd neu: [RecognizedItem], allItems: [RecognizedItem]) {
    for case .barcode(let b) in neu {
      // Nur der Code dieses PCs: https://<PC>/assistent#neu-<32 Zeichen>
      guard let t = b.payloadStringValue, let u = URL(string: t), u.scheme == "https", u.host == Bereich.assistent.host,
            let teil = u.fragment, teil.range(of: "^neu-[a-f0-9]{32}$", options: .regularExpression) != nil else { continue }
      let code = String(teil.dropFirst(4))
      s.stopScanning()
      s.delegate = nil
      s.dismiss(animated: true) { self.richteEin(code) }
      return
    }
  }

  private func richteEin(_ code: String) {
    if laeuft { return }
    laeuft = true
    sperrText.text = "Richte Face ID ein …"
    Task {
      do {
        try await Zugang.shared.einrichten(code: code, assistent: Bereich.assistent)
        fertig()
      } catch { beschrifte(error.localizedDescription) }
      laeuft = false
    }
  }

  override func viewWillLayoutSubviews() {
    super.viewWillLayoutSubviews()
    let quer = view.bounds.width > view.bounds.height
    let weg = quer && (selectedViewController as? Seite)?.bereich.spiel == true
    if tabBar.isHidden != weg { tabBar.isHidden = weg }
  }
}

final class Seite: UIViewController, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate, WKScriptMessageHandlerWithReply {
  let bereich: Bereich
  private var start: URL { bereich.adresse }
  private var web: WKWebView!
  private let hinweis = UIStackView()
  private let laedt = UIActivityIndicatorView(style: .large)
  private var ladungen: [WKDownload: URL] = [:]
  /// Das Büro verlangt eine Anmeldung, die App ist aber noch gesperrt.
  private var willAnmelden = false
  private var anmeldungen = 0
  private var reserveDran = false

  init(_ b: Bereich) {
    bereich = b
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) { fatalError() }

  override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = grund
    let k = WKWebViewConfiguration()
    k.allowsInlineMediaPlayback = true
    if bereich.adresse == Bereich.assistent, let js = Bundle.main.url(forResource: "Seite", withExtension: "js").flatMap({ try? String(contentsOf: $0, encoding: .utf8) }), Zugang.shared.eingerichtet {
      einhaengen(k.userContentController, js)
    }
    web = WKWebView(frame: view.bounds, configuration: k)
    web.isOpaque = false
    web.backgroundColor = grund
    // Die Seiten kennen die Ränder für Kamera und Balken selbst (viewport-fit=cover); über der Leiste ist Schluss.
    web.scrollView.contentInsetAdjustmentBehavior = .never
    web.scrollView.bounces = false
    web.navigationDelegate = self
    web.uiDelegate = self
    web.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(web)
    NSLayoutConstraint.activate([
      web.topAnchor.constraint(equalTo: view.topAnchor), web.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
      web.leadingAnchor.constraint(equalTo: view.leadingAnchor), web.trailingAnchor.constraint(equalTo: view.trailingAnchor),
    ])
    baueHinweis()
    laedt.color = gold
    laedt.accessibilityLabel = "\(bereich.titel) wird geladen"
    laedt.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(laedt)
    NSLayoutConstraint.activate([laedt.centerXAnchor.constraint(equalTo: view.centerXAnchor), laedt.centerYAnchor.constraint(equalTo: view.centerYAnchor)])
    laden()
  }

  func wiederDa() { if isViewLoaded, !hinweis.isHidden { laden() } }

  // ---- Anmeldung mit dem Schlüssel der App (Zugang.swift) ----

  private var eingehaengt = false
  private func einhaengen(_ c: WKUserContentController, _ js: String) {
    if eingehaengt { return }
    eingehaengt = true
    c.addScriptMessageHandler(self, contentWorld: .page, name: "schluessel")
    c.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
  }

  func entsperrt() {
    guard isViewLoaded else { return }
    anmeldungen = 0
    if bereich.adresse == Bereich.assistent {
      if !eingehaengt, let js = Bundle.main.url(forResource: "Seite", withExtension: "js").flatMap({ try? String(contentsOf: $0, encoding: .utf8) }) {
        einhaengen(web.configuration.userContentController, js)
        return laden()
      }
      web.evaluateJavaScript("window.vanillaskyEntsperrt?.()")
    }
    // Die Anmeldeseite kann auch von vor dem Einrichten stammen.
    if willAnmelden || aufAnmeldung { meldeAn() } else { wiederDa() }
  }

  private var aufAnmeldung: Bool { web.url.map { $0.host == Bereich.buero.host && $0.port == Bereich.buero.port && $0.path == "/login" } ?? false }

  /// Ein anderer Bereich hat sich im Büro angemeldet: Die Sitzung gilt hier auch.
  func bueroOffen() { if isViewLoaded, aufAnmeldung { laden() } }

  func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
    let von = m.frameInfo.securityOrigin
    guard m.frameInfo.isMainFrame, von.protocol == "https", von.host == Bereich.assistent.host, von.port == Bereich.assistent.port ?? 0, let frage = m.body as? String, Zugang.shared.offen else {
      return replyHandler(nil, "gesperrt")
    }
    Task {
      do { replyHandler(try await Zugang.shared.antwort(frage: frage, assistent: Bereich.assistent), nil) } catch { replyHandler(nil, error.localizedDescription) }
    }
  }

  /// Das Büro zeigt seine Anmeldeseite: im Hintergrund anmelden. Klappt es nicht, bleibt die Seite mit dem Passwort.
  private func meldeAn() {
    guard Zugang.shared.eingerichtet, anmeldungen < 2 else { return }
    guard Zugang.shared.offen else { willAnmelden = true; return }
    willAnmelden = false
    anmeldungen += 1
    Task {
      do {
        let kekse = try await Zugang.shared.bueroSitzung(assistent: Bereich.assistent, buero: Bereich.buero)
        guard !kekse.isEmpty else { throw Meldung(text: "Das Büro hat keine Sitzung geschickt.") }
        for k in kekse { await web.configuration.websiteDataStore.httpCookieStore.setCookie(k) }
        laden()
        tabBarController?.viewControllers?.forEach { if $0 !== self { ($0 as? Seite)?.bueroOffen() } }
      } catch {
        // Sagen, woran es liegt, statt still auf der Passwort-Seite zu bleiben.
        guard presentedViewController == nil, view.window != nil else { return }
        let a = UIAlertController(title: "Face ID im Büro", message: error.localizedDescription + "\n\nDu kannst dich hier auch mit Name und Passwort anmelden.", preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default))
        present(a, animated: true)
      }
    }
  }

  @objc func laden() {
    guard isViewLoaded else { return }
    reserveDran = false
    hinweis.isHidden = true
    web.isHidden = false
    laedt.startAnimating()
    web.load(URLRequest(url: start, timeoutInterval: 15))
  }

  private func baueHinweis() {
    let titel = UILabel()
    titel.text = "„\(bereich.titel)“ ist nicht erreichbar"
    titel.font = .preferredFont(forTextStyle: .title2)
    titel.textColor = gold
    let text = UILabel()
    text.text = bereich.hinweis
    text.font = .preferredFont(forTextStyle: .body)
    text.textColor = UIColor(red: 0xF1 / 255, green: 0xEB / 255, blue: 0xE3 / 255, alpha: 1)
    for l in [titel, text] { l.numberOfLines = 0; l.adjustsFontForContentSizeCategory = true }
    var stil = UIButton.Configuration.filled()
    stil.title = "Nochmal versuchen"
    stil.baseBackgroundColor = titel.textColor
    stil.baseForegroundColor = grund
    let knopf = UIButton(configuration: stil)
    knopf.addTarget(self, action: #selector(laden), for: .touchUpInside)
    hinweis.axis = .vertical
    hinweis.spacing = 20
    hinweis.isHidden = true
    [titel, text, knopf].forEach(hinweis.addArrangedSubview)
    hinweis.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(hinweis)
    NSLayoutConstraint.activate([
      hinweis.centerYAnchor.constraint(equalTo: view.centerYAnchor),
      hinweis.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 28),
      hinweis.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -28),
    ])
  }

  func webView(_ w: WKWebView, didCommit n: WKNavigation!) {
    laedt.stopAnimating()
    if aufAnmeldung { meldeAn() }
  }

  private func zeigeHinweis() {
    if let r = bereich.reserve, !reserveDran {
      reserveDran = true
      web.load(URLRequest(url: r, timeoutInterval: 15))
      return
    }
    laedt.stopAnimating()
    web.isHidden = true
    hinweis.isHidden = false
  }

  private func eigene(_ u: URL) -> Bool { u.scheme == "https" && u.host.map(Bereich.rechner.contains) == true }

  // Jeder Bereich bleibt auf dem eigenen PC. Fremde Seiten öffnen in Safari, alles außer Webadressen bleibt zu.
  func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
    guard let u = a.request.url else { return decisionHandler(.cancel) }
    // Eingebettete Rahmen (Spiele im Hub) entscheidet die Seite selbst.
    if a.shouldPerformDownload { return decisionHandler(eigene(u) || u.scheme == "blob" ? .download : .cancel) }
    if eigene(u) || u.scheme == "about" || u.scheme == "blob" || a.targetFrame?.isMainFrame == false { return decisionHandler(.allow) }
    if a.navigationType == .linkActivated { extern(u) }
    decisionHandler(.cancel)
  }

  // Tailscale antwortet mit 502, wenn am PC kein Büro läuft.
  func webView(_ w: WKWebView, decidePolicyFor r: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
    if r.isForMainFrame, let h = r.response as? HTTPURLResponse, h.statusCode >= 500 {
      decisionHandler(.cancel)
      return zeigeHinweis()
    }
    decisionHandler(r.canShowMIMEType ? .allow : .download)
  }

  func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
    if let u = a.request.url {
      if eigene(u) { w.load(a.request) } else { extern(u) }
    }
    return nil
  }

  private func extern(_ u: URL) { if u.scheme == "https" || u.scheme == "http" { UIApplication.shared.open(u) } }

  func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
    let f = e as NSError
    // Abgebrochen (neu geladen oder oben selbst gestoppt) ist kein Ausfall.
    if f.code != NSURLErrorCancelled && !(f.domain == "WebKitErrorDomain" && f.code == 102) { zeigeHinweis() }
  }

  // Dateien vom Assistenten: laden und das Teilen-Blatt zeigen.
  func webView(_ w: WKWebView, navigationAction: WKNavigationAction, didBecome d: WKDownload) { d.delegate = self }
  func webView(_ w: WKWebView, navigationResponse: WKNavigationResponse, didBecome d: WKDownload) { d.delegate = self }

  func download(_ d: WKDownload, decideDestinationUsing r: URLResponse, suggestedFilename name: String, completionHandler: @escaping (URL?) -> Void) {
    let ordner = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
    let ziel = ordner.appendingPathComponent((name as NSString).lastPathComponent)
    ladungen[d] = ziel
    completionHandler(ziel)
  }

  func downloadDidFinish(_ d: WKDownload) {
    guard let datei = ladungen.removeValue(forKey: d) else { return }
    let blatt = UIActivityViewController(activityItems: [datei], applicationActivities: nil)
    blatt.popoverPresentationController?.sourceView = view
    present(blatt, animated: true)
  }

  func download(_ d: WKDownload, didFailWithError e: Error, resumeData: Data?) { ladungen[d] = nil }

  // Mikrofon fürs Diktieren: iOS fragt einmal für die App, danach nur für die eigene Seite ohne neue Frage.
  func webView(_ w: WKWebView, requestMediaCapturePermissionFor o: WKSecurityOrigin, initiatedByFrame f: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
    decisionHandler(o.host == start.host && !bereich.spiel ? .grant : .prompt)
  }

  // iOS beendet die Seite im Hintergrund bei Speichermangel; sonst bliebe sie schwarz.
  func webViewWebContentProcessDidTerminate(_ w: WKWebView) { laden() }

  func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping () -> Void) {
    let a = UIAlertController(title: nil, message: m, preferredStyle: .alert)
    a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
    present(a, animated: true)
  }

  func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
    let a = UIAlertController(title: nil, message: m, preferredStyle: .alert)
    a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel) { _ in completionHandler(false) })
    a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
    present(a, animated: true)
  }

  func webView(_ w: WKWebView, runJavaScriptTextInputPanelWithPrompt m: String, defaultText: String?, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
    let a = UIAlertController(title: nil, message: m, preferredStyle: .alert)
    a.addTextField { $0.text = defaultText }
    a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel) { _ in completionHandler(nil) })
    a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(a.textFields?.first?.text) })
    present(a, animated: true)
  }
}
