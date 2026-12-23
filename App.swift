// VanillaSky fürs iPhone: mehrere Bereiche (Info.plist, „Bereiche“), jeder zeigt eine Webseite im Vollbild. Alles andere
// machen die Seiten selbst, deshalb muss die App bei Änderungen daran nicht neu gebaut werden. Gebaut ohne Xcode-Projekt (.github/workflows/ios.yml).
import UIKit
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

  // vanillasky:// (Tipp auf eine Mitteilung) holt nur das Büro nach vorn; aus der Adresse wird nichts übernommen.
  func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
    guard let leiste = window?.rootViewController as? Leiste else { return }
    leiste.selectedIndex = 0
    (leiste.selectedViewController as? Seite)?.wiederDa()
  }

  func sceneWillEnterForeground(_ scene: UIScene) { ((window?.rootViewController as? Leiste)?.selectedViewController as? Seite)?.wiederDa() }
}

private let grund = UIColor(red: 0x0D / 255, green: 0x0A / 255, blue: 0x09 / 255, alpha: 1)
private let gold = UIColor(red: 0xE9 / 255, green: 0xB8 / 255, blue: 0x66 / 255, alpha: 1)

struct Bereich {
  let titel: String, symbol: String, adresse: URL, hinweis: String
  /// Spiele nutzen im Querformat den ganzen Bildschirm.
  let spiel: Bool

  static let alle: [Bereich] = (Bundle.main.object(forInfoDictionaryKey: "Bereiche") as! [[String: Any]]).map {
    Bereich(titel: $0["Titel"] as! String, symbol: $0["Symbol"] as! String, adresse: URL(string: $0["Adresse"] as! String)!,
            hinweis: $0["Hinweis"] as! String, spiel: $0["Spiel"] as? Bool ?? false)
  }
}

final class Leiste: UITabBarController {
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
    // Für die Prüfung im Simulator: -bereich 2
    selectedIndex = min(UserDefaults.standard.integer(forKey: "bereich"), Bereich.alle.count - 1)
  }

  override func viewWillLayoutSubviews() {
    super.viewWillLayoutSubviews()
    let quer = view.bounds.width > view.bounds.height
    let weg = quer && (selectedViewController as? Seite)?.bereich.spiel == true
    if tabBar.isHidden != weg { tabBar.isHidden = weg }
  }
}

final class Seite: UIViewController, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
  let bereich: Bereich
  private var start: URL { bereich.adresse }
  private var web: WKWebView!
  private let hinweis = UIStackView()
  private let laedt = UIActivityIndicatorView(style: .large)
  private var ladungen: [WKDownload: URL] = [:]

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

  func wiederDa() { if !hinweis.isHidden { laden() } }

  @objc private func laden() {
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

  func webView(_ w: WKWebView, didCommit n: WKNavigation!) { laedt.stopAnimating() }

  private func zeigeHinweis() {
    laedt.stopAnimating()
    web.isHidden = true
    hinweis.isHidden = false
  }

  private func eigene(_ u: URL) -> Bool { u.scheme == start.scheme && u.host == start.host && u.port == start.port }

  // Jeder Bereich bleibt auf seiner Adresse. Fremde Seiten öffnen in Safari, alles außer Webadressen bleibt zu.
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
