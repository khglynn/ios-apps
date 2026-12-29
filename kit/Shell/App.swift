import UIKit
import WebKit

/// What makes one of these apps itself, as its apps/<name>/project.yml says it (the KHG keys it puts in Info.plist).
enum App {
    static let name = said("CFBundleDisplayName")
    /// The live site this app is a window onto.
    static let site = URL(string: said("KHGSite"))!
    /// Another site's sign-in page that the site sends people to, and the path on the site it sends them back to.
    static let signIn = info["KHGSignIn"] as? String
    static let signInReturn = info["KHGSignInReturn"] as? String
    /// The domain of the sign-in that stands in front of the whole site (Cloudflare Access's). It opens in here like a page of the
    /// site's, because the cookie it leaves behind is what lets the site open, and another browser's cookie does nothing for this one.
    static let door = info["KHGDoor"] as? String
    /// The headline's typeface, one of UIAppFonts. The phone's own without one.
    static let face = info["KHGFace"] as? String
    /// The site doesn't know there's a clock at the top or a bar at the bottom, so its page gets the room between them.
    static let inset = info["KHGInset"] as? Bool ?? false
    /// What the screen for no signal says, under its headline.
    static let noSignal = said("KHGNoSignal")

    /// Ships the site inside it (Carried.swift), instead of opening the live one.
    static let carries = info["KHGCarries"] as? Bool ?? false
    /// Where this app's page is: the live site, or the copy it carries.
    static let home = carries ? URL(string: "\(Carried.scheme)://\(site.host()!)/")! : site
    /// The site a carried copy is kept in step with. A Simulator check can name another (KHG_SITE), a build someone installs can't.
    static var source: URL {
        #if DEBUG
        if let other = ProcessInfo.processInfo.environment["KHG_SITE"].flatMap(URL.init(string:)) { return other }
        #endif
        return site
    }
    /// A page of the site's, at the address it has in this app.
    static func inside(_ url: URL) -> URL {
        guard carries, var parts = URLComponents(url: url, resolvingAgainstBaseURL: true) else { return url }
        parts.scheme = Carried.scheme
        // A site can be one folder of its address (eachie.ai/iphone). That folder is the top of the copy.
        let folder = site.path().hasSuffix("/") ? String(site.path().dropLast()) : site.path()
        if !folder.isEmpty, parts.path == folder || parts.path.hasPrefix(folder + "/") { parts.path.removeFirst(folder.count) }
        if parts.path.isEmpty { parts.path = "/" }
        return parts.url ?? home
    }
    static func isInside(_ url: URL) -> Bool { carries ? url.scheme == Carried.scheme : isHome(url) }

    /// What this app sells: the products.json in its App folder (kit/SHOP.md). Nil in an app without one.
    @MainActor static let shop = ShopDoor(till: AppleTill(), home: home)

    /// `Glance/1`: it has widgets, so what the page says for them has somewhere to go (Glances.swift).
    @MainActor static let userAgent = "Mobile/15E148 \(name.filter(\.isLetter))App/\(said("CFBundleShortVersionString"))" + (AppFeatures.all.contains { $0 is Glances } ? " Glance/1" : "")

    /// A page of the site's own.
    static func isHome(_ url: URL) -> Bool { url.scheme == "https" && url.host() == site.host() }
    static func isDoor(_ url: URL) -> Bool { door.map { url.scheme == "https" && ".\(url.host() ?? "")".hasSuffix(".\($0)") } ?? false }
    static func isSignInReturn(_ url: URL) -> Bool { isHome(url) && signInReturn != nil && url.path() == signInReturn }

    private static let info = Bundle.main.infoDictionary ?? [:]
    private static func said(_ key: String) -> String {
        guard let value = info[key] as? String else { fatalError("\(key) isn't in the app's project.yml") }
        return value
    }
}

/// Something an app does that its page can't. The page says what's going on (`window.webkit.messageHandlers.kevinhg.postMessage`),
/// and every feature hears all of it. Each app lists its own in `AppFeatures.all`.
@MainActor protocol Feature {
    func start()
    /// The web view is made and no page has opened in it yet. A script added here goes when a newer copy of a carried page comes in.
    func opened(_ web: WKWebView)
    func hear(_ message: [String: Any])
}
extension Feature {
    func start() {}
    func opened(_ web: WKWebView) {}
}

@main final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Not under kit/ShopChecks, which runs inside the app and has a shop of its own.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil { App.shop?.start() }
        AppFeatures.all.forEach { $0.start() }
        return true
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private let screen = WebScreen()

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = screen
        window.makeKeyAndVisible()
        self.window = window
        screen.open(options.userActivities.compactMap(\.webpageURL).first ?? options.urlContexts.first?.url)
    }
    /// A link of the site's that iOS gives the app: only those its apple-app-site-association names.
    func scene(_ scene: UIScene, continue activity: NSUserActivity) { screen.open(activity.webpageURL) }
    /// A tap on the app's own card on the lock screen, or in the Dynamic Island.
    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) { screen.open(contexts.first?.url) }
}
