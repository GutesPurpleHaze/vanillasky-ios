// VanillaSky fürs iPhone: zeigt das Büro vom PC im Vollbild. Alles andere macht die Seite selbst, deshalb muss die App
// bei Änderungen am Büro nicht neu gebaut werden. Gebaut ohne Xcode-Projekt (.github/workflows/ios.yml).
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
    window?.rootViewController = Buero()
    window?.makeKeyAndVisible()
  }

  // vanillasky:// (Tipp auf eine Mitteilung) holt nur das Büro nach vorn; aus der Adresse wird nichts übernommen.
  func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {}

  func sceneWillEnterForeground(_ scene: UIScene) { (window?.rootViewController as? Buero)?.wiederDa() }
}

final class Buero: UIViewController, WKNavigationDelegate, WKUIDelegate {
  private let start = URL(string: Bundle.main.object(forInfoDictionaryKey: "BueroAdresse") as! String)!
  private let grund = UIColor(red: 0x0D / 255, green: 0x0A / 255, blue: 0x09 / 255, alpha: 1)
  private var web: WKWebView!
  private let hinweis = UIStackView()

  override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = grund
    let k = WKWebViewConfiguration()
    k.allowsInlineMediaPlayback = true
    web = WKWebView(frame: view.bounds, configuration: k)
    web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    web.isOpaque = false
    web.backgroundColor = grund
    // Die Seite kennt die Ränder für Kamera und Balken selbst (viewport-fit=cover).
    web.scrollView.contentInsetAdjustmentBehavior = .never
    web.scrollView.bounces = false
    web.navigationDelegate = self
    web.uiDelegate = self
    view.addSubview(web)
    baueHinweis()
    laden()
  }

  func wiederDa() { if !hinweis.isHidden { laden() } }

  @objc private func laden() {
    hinweis.isHidden = true
    web.isHidden = false
    web.load(URLRequest(url: start, timeoutInterval: 15))
  }

  private func baueHinweis() {
    let titel = UILabel()
    titel.text = "Dein Büro ist nicht erreichbar"
    titel.font = .preferredFont(forTextStyle: .title2)
    titel.textColor = UIColor(red: 0xE9 / 255, green: 0xB8 / 255, blue: 0x66 / 255, alpha: 1)
    let text = UILabel()
    text.text = "Prüfe kurz:\n• Ist Tailscale am iPhone eingeschaltet?\n• Ist dein PC an und nicht im Ruhezustand?\n• Läuft VanillaSky am PC?"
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

  private func zeigeHinweis() {
    web.isHidden = true
    hinweis.isHidden = false
  }

  private func istBuero(_ u: URL) -> Bool { u.scheme == start.scheme && u.host == start.host && u.port == start.port }

  // Nur das Büro läuft in der App. Fremde Seiten öffnen in Safari, alles außer Webadressen bleibt zu.
  func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
    guard let u = a.request.url else { return decisionHandler(.cancel) }
    if istBuero(u) || u.scheme == "about" || u.scheme == "blob" { return decisionHandler(.allow) }
    if a.navigationType == .linkActivated { extern(u) }
    decisionHandler(.cancel)
  }

  // Tailscale antwortet mit 502, wenn am PC kein Büro läuft.
  func webView(_ w: WKWebView, decidePolicyFor r: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
    if r.isForMainFrame, let h = r.response as? HTTPURLResponse, h.statusCode >= 500 {
      decisionHandler(.cancel)
      return zeigeHinweis()
    }
    decisionHandler(.allow)
  }

  func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
    if let u = a.request.url {
      if istBuero(u) { w.load(a.request) } else { extern(u) }
    }
    return nil
  }

  private func extern(_ u: URL) { if u.scheme == "https" || u.scheme == "http" { UIApplication.shared.open(u) } }

  func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
    let f = e as NSError
    // Abgebrochen (neu geladen oder oben selbst gestoppt) ist kein Ausfall.
    if f.code != NSURLErrorCancelled && !(f.domain == "WebKitErrorDomain" && f.code == 102) { zeigeHinweis() }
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
}
