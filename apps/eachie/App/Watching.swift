#if DEBUG
import UIKit
import WebKit

/// Never merged: which gestures the app notices during a swipe from the edge.
@MainActor final class Watching: NSObject, Feature {
    private let label = UILabel()
    private var seen: [String] = []
    private weak var web: WKWebView?
    func opened(_ web: WKWebView) {
        self.web = web
        label.accessibilityIdentifier = "watching"; label.isUserInteractionEnabled = false
        label.font = .systemFont(ofSize: 9); label.textColor = .yellow; label.numberOfLines = 0
        label.frame = CGRect(x: 8, y: 560, width: 386, height: 280)
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
    }
    private var watched = Set<ObjectIdentifier>()
    private func look() {
        guard let web, let window = web.window else { return }
        if label.superview == nil { window.addSubview(label) }
        var all: [UIGestureRecognizer] = window.gestureRecognizers ?? []
        var up: UIView? = web
        while let one = up, one !== window { all += one.gestureRecognizers ?? []; up = one.superview }
        for g in all where !watched.contains(ObjectIdentifier(g)) {
            watched.insert(ObjectIdentifier(g)); g.addTarget(self, action: #selector(noticed(_:)))
            seen.append("has \(type(of: g)) on \(type(of: g.view!)) enabled=\(g.isEnabled)")
        }
        label.text = "canGoBack=\(web.canGoBack) behind=\(web.backForwardList.backList.count) swipes=\(web.allowsBackForwardNavigationGestures) web=\(web.frame) window=\(window.bounds); " + seen.suffix(24).joined(separator: "; ")
        label.accessibilityLabel = label.text
    }
    @objc private func noticed(_ g: UIGestureRecognizer) { seen.append("\(type(of: g)) \(g.state.rawValue)") }
}
#endif
