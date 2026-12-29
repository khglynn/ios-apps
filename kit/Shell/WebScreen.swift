import AudioToolbox
import Network
import SwiftUI
import WebKit

/// The app's one screen: the live site, edge to edge. A change to the site is in the app the next time the page opens, as in a
/// browser, and the site's own service worker is what opens it with no signal.
final class WebScreen: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    private lazy var web: WKWebView = {
        let config = WKWebViewConfiguration()
        // A service worker runs in an app only on the sites under WKAppBoundDomains, and only with this on. The price is that no
        // other site can be opened in this view: those go to the browser, or to SignIn.
        if let carried { carried.prepare(config) } else { config.limitsNavigationsToAppBoundDomains = true }
        config.allowsInlineMediaPlayback = true
        config.applicationNameForUserAgent = App.userAgent
        config.userContentController.add(self, name: "kevinhg")
        App.shop?.dress(config.userContentController)
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.scrollView.contentInsetAdjustmentBehavior = .never     // the site leaves room for the clock and the home bar itself
        web.isOpaque = false
        web.backgroundColor = .ground
        web.underPageBackgroundColor = .ground
        #if DEBUG
        web.isInspectable = true
        #endif
        return web
    }()
    private let carried = App.carries ? Carried() : nil
    private let signIn = SignIn()
    private let files = Files()
    private let network = NWPathMonitor()
    private var trouble: UIViewController?
    /// The launch screen's picture, kept up until the page has painted: a web view takes a moment to start, and is blank till then.
    /// For an app with a picture named Opening, whose page says {ready: true}.
    private var cover: UIView?
    private var opened = false

    override var preferredStatusBarStyle: UIStatusBarStyle { .default }     // light on dark, dark on light

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .ground
        fill(with: web, inset: App.inset)
        if let picture = UIImage(named: "Opening") { coverUp(with: picture) }
        Page.web = web
        AppFeatures.all.forEach { $0.opened(web) }
        carried?.opened(web)
        network.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in if self?.trouble != nil { self?.load(App.site) } }
        }
        network.start(queue: .main)
    }

    /// The site's front page, or the page of it that opened the app. One already up only moves to the part that's asked for.
    func open(_ url: URL?) {
        guard let url, App.isHome(url) else { if !opened { load(App.site) }; return }
        if opened, let part = url.fragment(), url.path() == App.site.path() {
            // A browser says nothing of an address that's already there, so a second tap on the same widget would do nothing.
            web.callAsyncJavaScript("const was = location.href; location.hash = part; if (location.href === was) dispatchEvent(new HashChangeEvent('hashchange', { oldURL: was, newURL: was }))", arguments: ["part": part], in: nil, in: .page)
        } else if App.isSignInReturn(url) || url.path() == App.site.path() {
            load(url)
        } else if !opened {
            load(App.site)
        }
    }
    private func load(_ url: URL) {
        opened = true
        web.load(URLRequest(url: App.inside(url)))
    }

    // MARK: Where a tap goes

    func webView(_ web: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler decide: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, let scheme = url.scheme, action.targetFrame?.isMainFrame != false else { return decide(.allow) }
        if App.isInside(url) {
            if action.shouldPerformDownload { return decide(.download) }
            // The site's own page in a new tab: there are no tabs, so it opens here, and a swipe from the edge goes back.
            if action.targetFrame == nil { decide(.cancel); return load(url) }
            return decide(.allow)
        }
        if App.isDoor(url) || ["about", "blob", "data"].contains(scheme) { return decide(.allow) }
        decide(.cancel)
        // Another company's sign-in, from the door. Google's refuses an app's own web view, and done in the browser it lets the
        // browser in, not the app.
        if let here = web.url, App.isDoor(here) { return say("That one only works in a browser", "Type your email here and use the code it sends you.") }
        if let page = App.signIn, url.absoluteString.hasPrefix(page), let window = view.window {
            signIn.begin(url, over: window) { [weak self] in self?.load($0) }
        } else {
            UIApplication.shared.open(url)
        }
    }

    private func say(_ headline: String, _ words: String) {
        let alert = UIAlertController(title: headline, message: words, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    /// The page wants to listen, or to use the camera live. iOS asks for the app, once and in the words of its project.yml; without
    /// this the page would ask again, in an address's name, each time it opened. (Taking a photo for a form needs nothing here.)
    func webView(_ web: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler decide: @escaping @MainActor (WKPermissionDecision) -> Void) {
        decide(frame.isMainFrame && origin.protocol == App.home.scheme && origin.host == App.home.host() ? .grant : .deny)
    }

    /// A file the page hands over: there's no downloads folder here, so the share sheet asks where it goes.
    func webView(_ web: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { files.take(download, over: self) }

    // MARK: When it doesn't open

    func webView(_ web: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler decide: @escaping @MainActor (WKNavigationResponsePolicy) -> Void) {
        let broken = response.isForMainFrame && (response.response as? HTTPURLResponse)?.statusCode ?? 200 >= 500
        decide(broken ? .cancel : .allow)
        if broken { show(Trouble(headline: "\(App.name) isn’t answering", words: "That’s not your phone. Try again in a minute.", again: again)) }
    }
    func webView(_ web: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        // Anything else is a page given up for another one, or a link that went to the browser.
        let none: Set<URLError.Code> = [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff, .timedOut, .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost, .secureConnectionFailed]
        guard let code = (error as? URLError)?.code, none.contains(code) else { return }
        show(Trouble(headline: "No signal yet", words: App.noSignal, again: again))
    }
    func webView(_ web: WKWebView, didCommit navigation: WKNavigation!) {
        show(nil)
        // The site leaves room for the clock itself. The door doesn't know there is one.
        web.scrollView.contentInsetAdjustmentBehavior = web.url.map(App.isDoor) == true ? .always : .never
    }
    /// iOS takes the page's memory back when it needs it, and leaves it blank.
    func webViewWebContentProcessDidTerminate(_ web: WKWebView) { web.reload() }

    private func again() { load(App.site) }
    private func show(_ next: Trouble?) {
        trouble?.view.removeFromSuperview()
        trouble?.removeFromParent()
        trouble = next.map(UIHostingController.init)
        guard let trouble else { return }
        addChild(trouble)
        fill(with: trouble.view)
        trouble.didMove(toParent: self)
    }

    private func coverUp(with picture: UIImage) {
        let cover = UIImageView(image: picture)
        cover.contentMode = .center
        cover.backgroundColor = .ground
        cover.isAccessibilityElement = true
        cover.accessibilityIdentifier = "opening"
        cover.accessibilityLabel = App.name
        fill(with: cover)
        self.cover = cover
        // A page that never says so is shown as it is.
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in self?.uncover() }
    }
    private func uncover() {
        guard let cover else { return }
        self.cover = nil
        UIView.animate(withDuration: 0.2, animations: { cover.alpha = 0 }, completion: { _ in cover.removeFromSuperview() })
    }

    private func fill(with one: UIView, inset: Bool = false) {
        let safe = view.safeAreaLayoutGuide
        one.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(one)
        NSLayoutConstraint.activate([
            one.topAnchor.constraint(equalTo: inset ? safe.topAnchor : view.topAnchor), one.bottomAnchor.constraint(equalTo: inset ? safe.bottomAnchor : view.bottomAnchor),
            one.leadingAnchor.constraint(equalTo: view.leadingAnchor), one.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
    }

    // MARK: What the page says

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        App.shop?.userContentController(controller, didReceive: message)       // it checks who's asking for itself
        let from = message.frameInfo.securityOrigin
        guard message.frameInfo.isMainFrame, from.protocol == App.home.scheme, from.host == App.home.host(), from.port == App.home.port ?? 0,
              let said = message.body as? [String: Any] else { return }
        if said["buzz"] != nil { Buzz.now() }
        if said["ready"] != nil {
            carried?.painted()
            // A page says it's ready a moment before it can be seen. A picture of it can't be taken until it can.
            if cover != nil { web.takeSnapshot(with: nil) { [weak self] _, _ in self?.uncover() } }
        }
        if let title = said["print"] as? String { print(title) }
        AppFeatures.all.forEach { $0.hear(said) }
    }
}

extension WebScreen {
    /// The phone's own print sheet, which can also save a PDF. `window.print()` does nothing in an app.
    private func print(_ title: String) {
        let sheet = UIPrintInteractionController.shared, info = UIPrintInfo(dictionary: nil)
        info.jobName = title
        sheet.printInfo = info
        sheet.printFormatter = web.viewPrintFormatter()
        sheet.present(animated: true)
    }
}

/// The phone's own vibration, which a page isn't allowed. The page and a notification can both ask for the same one.
@MainActor enum Buzz {
    private static var last = Date.distantPast
    static func now() {
        guard Date.now.timeIntervalSince(last) > 2 else { return }
        last = .now
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    }
}

/// Nothing to show yet, and why.
private struct Trouble: View {
    let headline: String, words: String, again: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image("Mark").resizable().scaledToFit().frame(width: 68).accessibilityHidden(true)
            Spacer()
            Text(headline.uppercased()).font(face(76)).lineSpacing(-10).minimumScaleFactor(0.6).accessibilityLabel(headline).accessibilityAddTraits(.isHeader)
            Text(words).font(.system(size: 19, weight: .medium)).lineSpacing(5)
            Spacer()
            Button(action: again) {
                Text("TRY AGAIN").font(face(28)).foregroundStyle(Color.ground).frame(maxWidth: .infinity, minHeight: 64).background(Color.accent, in: .capsule)
            }
            .accessibilityLabel("Try again")
        }
        .foregroundStyle(Color.ink)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color.ground, ignoresSafeAreaEdges: .all)
    }
    private func face(_ size: CGFloat) -> Font { App.face.map { .custom($0, fixedSize: size) } ?? .system(size: size, weight: .black).width(.condensed) }
}
