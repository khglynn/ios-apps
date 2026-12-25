import AuthenticationServices

/// Signing in on another site, which sends people back to a page of ours. That page has to be opened in the app, where the
/// cookie is that says who began it.
///
/// Its own app, if it's on the phone and takes the link, and otherwise Apple's sign-in sheet, which has the browser's cookies and
/// passwords. The first comes back as a link iOS gives us (SceneDelegate), the second to `back`. Both need the site to name the
/// app in /.well-known/apple-app-site-association (applinks and webcredentials). When the sheet won't open, the browser does.
@MainActor final class SignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var sheet: ASWebAuthenticationSession?
    private weak var window: UIWindow?

    func begin(_ url: URL, over window: UIWindow, back: @escaping (URL) -> Void) {
        self.window = window
        Task {
            if await UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { return }
            let sheet = ASWebAuthenticationSession(url: url, callback: .https(host: App.site.host()!, path: App.signInReturn!)) { done, error in
                Task { @MainActor in
                    if let done { back(done) }
                    else if (error as? ASWebAuthenticationSessionError)?.code != .canceledLogin { await UIApplication.shared.open(url) }
                }
            }
            sheet.presentationContextProvider = self
            self.sheet = sheet
            sheet.start()
        }
    }
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { window ?? ASPresentationAnchor() }
}
