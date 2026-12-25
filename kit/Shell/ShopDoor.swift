import WebKit

/// The door between a page and the app's shop (Shop.swift). It puts tips.js in the page, which posts `{shop: {...}}` to `kevinhg` and
/// hears back in the window event `kevinhg:shop`. Only the site's own page, in the main frame, is listened to or told anything.
///
/// It's a message handler of its own, so an app that isn't on this kit can put it on its web view (SHOP.md, "Festival").
@MainActor final class ShopDoor: NSObject, WKScriptMessageHandler {
    private let shop: Shop, home: URL, script: String
    private weak var web: WKWebView?

    /// `home`: where the app's page is, `https://…`, `app://…` or `capacitor://…`. `script`: tips.js.
    init(_ shop: Shop, home: URL, script: String) {
        self.shop = shop
        self.home = home
        self.script = script
        super.init()
        shop.say = { [weak self] in self?.tell($0) }
    }
    /// The shop in this app's products.json. Nil in an app that has none.
    convenience init?(till: Till, home: URL) {
        let kept = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        guard let list = Bundle.main.url(forResource: "products", withExtension: "json"), let products = try? Data(contentsOf: list),
              let tips = Bundle.main.url(forResource: "tips", withExtension: "js"), let script = try? String(contentsOf: tips, encoding: .utf8),
              let shop = Shop(products: products, till: till, file: kept.appendingPathComponent("shop.json")) else { return nil }
        self.init(shop, home: home, script: script)
    }

    /// Call it as the app launches.
    func start() { shop.start() }
    /// Call it before the first page opens.
    func dress(_ pages: WKUserContentController) { pages.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true)) }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let from = message.frameInfo.securityOrigin
        guard message.frameInfo.isMainFrame, from.protocol == home.scheme, from.host == home.host, from.port == home.port ?? 0,
              let said = message.body as? [String: Any], let asked = said["shop"] as? [String: Any] else { return }
        web = message.webView
        Task { await shop.hear(asked) }
    }

    private func tell(_ detail: [String: Any]) {
        guard let web, let at = web.url, at.scheme == home.scheme, at.host == home.host, at.port == home.port else { return }
        web.callAsyncJavaScript("window.dispatchEvent(new CustomEvent('kevinhg:shop', { detail }))", arguments: ["detail": detail], in: nil, in: .page)
    }
}
