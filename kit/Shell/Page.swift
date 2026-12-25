import WebKit

/// The page that's open, for a feature that has something to say back to it.
@MainActor enum Page {
    /// Set by WebScreen, before the first page opens.
    static weak var web: WKWebView?

    /// Says it as a window event, with what there is to say in `detail`.
    static func tell(_ event: String, _ detail: [String: Any]) {
        guard let web, web.url.map(App.isInside) == true else { return }
        web.callAsyncJavaScript("window.dispatchEvent(new CustomEvent(event, { detail }))", arguments: ["event": event, "detail": detail], in: nil, in: .page)
    }
}
