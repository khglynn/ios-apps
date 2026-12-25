import UIKit
import UniformTypeIdentifiers
import WebKit

/// The site, carried inside the app: for one whose pages stand alone, with nobody signed in (KHGCarries in its project.yml).
/// It opens with no signal from the very first tap, and SiteStore keeps the copy in step with the live site.
///
/// The page is served as app://<the site's host>/, so what it saves (localStorage) is the app's own and stays put when the copy
/// changes. It reaches the live site by its full address.
@MainActor final class Carried: NSObject, WKURLSchemeHandler {
    nonisolated static let scheme = "app"
    /// A newer copy is swapped in when someone comes back after this long, never while they're in the middle of something.
    private static let away: TimeInterval = 30 * 60
    private static let between: TimeInterval = 10 * 60

    private let store: SiteStore
    private var folder: URL
    private weak var web: WKWebView?
    private var left: Date?
    private var asked: Date?

    override init() {
        let info = Bundle.main.infoDictionary
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        store = SiteStore(site: App.source, shell: info?["KHGShell"] as? Int ?? 1,
                          binary: "\(info?["CFBundleShortVersionString"] ?? "") (\(info?["CFBundleVersion"] ?? ""))",
                          shipped: Bundle.main.bundleURL.appendingPathComponent("site", isDirectory: true),
                          // NoCloud isn't in the phone's backup: it's all on the site.
                          root: library.appendingPathComponent("NoCloud/site", isDirectory: true), fetch: Carried.fetch)
        folder = store.folderToOpen()
        super.init()
        let note = NotificationCenter.default
        note.addObserver(self, selector: #selector(gone), name: UIApplication.didEnterBackgroundNotification, object: nil)
        note.addObserver(self, selector: #selector(back), name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    /// Before the web view is made: the files, what the person has saved, and which copy this is (`window.appCopy`, for the
    /// page's own problem reports).
    func prepare(_ config: WKWebViewConfiguration) {
        config.setURLSchemeHandler(self, forURLScheme: Carried.scheme)
        config.userContentController.addUserScript(WKUserScript(source: Keepsake.script() + copyScript(), injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }
    func opened(_ web: WKWebView) {
        self.web = web
        // Once the page has had the network to itself.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.look() }
    }
    /// The page painted: this copy is good.
    func painted() { store.markReady() }
    /// The person deleted what they'd saved, so the spare copy goes too. The page has to leave something in its place: a page that
    /// finds nothing at all is given the spare back.
    func forget() { Keepsake.forget() }

    private func copyScript() -> String {
        let s = store.status()
        return "window.appCopy = { release: '\(s["release"] ?? "")', from: '\(s["from"] ?? "")' };"
    }

    // MARK: Keeping up

    @objc private func gone() {
        left = Date()
        if let web { Keepsake.save(from: web) }
    }
    @objc private func back() {
        if let l = left, Date().timeIntervalSince(l) >= Carried.away, store.hasNext, let web {
            folder = store.folderToOpen()
            let content = web.configuration.userContentController
            content.removeAllUserScripts()
            content.addUserScript(WKUserScript(source: Keepsake.script() + copyScript(), injectionTime: .atDocumentStart, forMainFrameOnly: true))
            web.load(URLRequest(url: App.home))
        }
        left = nil
        look()
    }
    /// Ask the site if there's something newer, at most every ten minutes.
    private func look() {
        guard App.live, asked.map({ Date().timeIntervalSince($0) >= Carried.between }) ?? true else { return }
        asked = Date()
        let store = store
        Task.detached(priority: .utility) { NSLog("KHG copy: %@", "\(await store.check())") }
    }
    /// One file from the live site, whole or not at all.
    private static let fetch: (URL) async throws -> Data = { url in
        // The page itself by its real address: a host can answer /index.html with a redirect to it (Vercel does).
        let url = url.lastPathComponent == "index.html" ? url.deletingLastPathComponent() : url
        var r = URLRequest(url: url, cachePolicy: .reloadRevalidatingCacheData, timeoutInterval: 30)
        r.httpShouldHandleCookies = false
        let (data, answer) = try await URLSession.shared.data(for: r)
        guard let h = answer as? HTTPURLResponse, h.statusCode == 200, h.url?.host() == url.host() else { throw URLError(.badServerResponse) }
        return data
    }

    // MARK: The files

    func webView(_ web: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url else { return task.didFailWithError(URLError(.badURL)) }
        let path = url.path().isEmpty || url.path() == "/" ? "/index.html" : url.path()
        let file = folder.appendingPathComponent(String(path.dropFirst()))
        let data = SiteStore.safe(path) ? try? Data(contentsOf: file, options: .mappedIfSafe) : nil
        let type = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        let words = type.hasPrefix("text/") || type.hasSuffix("json") || type.hasSuffix("javascript")
        let head = HTTPURLResponse(url: url, statusCode: data == nil ? 404 : 200, httpVersion: "HTTP/1.1", headerFields: [
            "Content-Type": words ? "\(type); charset=utf-8" : type, "Content-Length": "\(data?.count ?? 0)", "Cache-Control": "no-cache",
        ])!
        task.didReceive(head)
        task.didReceive(data ?? Data())
        task.didFinish()
    }
    func webView(_ web: WKWebView, stop task: any WKURLSchemeTask) {}
}

/// What the person has saved, twice. iOS may clear a web view's storage when a phone runs out of room, and with it whatever the
/// page keeps there. So the app keeps a copy among its own files each time it's put away, and gives it back to a page that finds
/// its storage empty. It never leaves the phone except in the phone's own backup, as the page's storage does.
@MainActor private enum Keepsake {
    private static let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("kept.json")

    static func save(from web: WKWebView) {
        web.evaluateJavaScript("JSON.stringify(Object.fromEntries(Object.entries(localStorage)))") { said, _ in
            guard let said = said as? String, let data = said.data(using: .utf8), said != "{}", data.count < 4_000_000 else { return }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
        }
    }
    static func forget() { try? FileManager.default.removeItem(at: file) }
    static func script() -> String {
        // Through JSONEncoder, so nothing in it can end the string it sits in.
        guard let kept = try? String(contentsOf: file, encoding: .utf8), let quoted = try? String(data: JSONEncoder().encode(kept), encoding: .utf8) else { return "" }
        return "try { if (!localStorage.length) for (const [k, v] of Object.entries(JSON.parse(\(quoted)))) localStorage.setItem(k, v); } catch {}\n"
    }
}
