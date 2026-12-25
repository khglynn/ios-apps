#if DEBUG
import UIKit
import WebKit

/// Never merged: how long until something is on the screen, and which gestures the app notices during a swipe from the edge.
@MainActor final class Watching: NSObject, Feature {
    private let label = UILabel()
    private var seen: [String] = [], times: [String] = [], painted = false
    private weak var web: WKWebView?
    private var watched = Set<ObjectIdentifier>()

    private static let born: Date = {
        var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride, name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        sysctl(&name, 4, &info, &size, nil, 0)
        let at = info.kp_proc.p_starttime
        return Date(timeIntervalSince1970: Double(at.tv_sec) + Double(at.tv_usec) / 1_000_000)
    }()
    private func mark(_ what: String, _ at: Date = Date()) { times.append(what + "=" + String(format: "%.2f", at.timeIntervalSince(Self.born))) }

    func start() { mark("launched") }
    func opened(_ web: WKWebView) {
        self.web = web
        mark("webview")
        web.configuration.userContentController.addUserScript(WKUserScript(source: """
        new PerformanceObserver((l) => { for (const e of l.getEntries()) webkit.messageHandlers.kevinhg.postMessage({ paint: e.name, at: performance.timeOrigin + e.startTime, from: performance.timeOrigin }) }).observe({ type: 'paint', buffered: true })
        """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        label.accessibilityIdentifier = "watching"; label.isUserInteractionEnabled = false; label.textColor = .clear
        label.frame = CGRect(x: 0, y: 0, width: 4, height: 4)
        Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        if ProcessInfo.processInfo.environment["KHG_PLAIN"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { web.load(URLRequest(url: URL(string: "app://eachie.ai/plain.html")!)) }
        }
    }
    func hear(_ message: [String: Any]) {
        if let what = message["paint"] as? String, let at = message["at"] as? Double, let from = message["from"] as? Double {
            mark("page starts", Date(timeIntervalSince1970: from / 1000)); mark(what, Date(timeIntervalSince1970: at / 1000))
        }
        if message["ready"] != nil { mark("page says ready") }
    }
    /// More than one colour below the clock.
    private func somethingShows(_ window: UIWindow) -> Bool {
        let size = CGSize(width: 60, height: 120), format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in window.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: false) }
        guard let data = image.cgImage?.dataProvider?.data as Data?, let row = image.cgImage?.bytesPerRow else { return false }
        var colours = Set<UInt32>()
        for y in stride(from: 20, to: 110, by: 2) { for x in stride(from: 4, to: 56, by: 2) { let i = y * row + x * 4; if i + 3 < data.count { colours.insert(UInt32(data[i]) << 16 | UInt32(data[i + 1]) << 8 | UInt32(data[i + 2])) } } }
        return colours.count > 12
    }
    private func look() {
        guard let web, let window = web.window else { return }
        if label.superview == nil { mark("window"); window.addSubview(label) }
        if !painted, somethingShows(window) { painted = true; mark("ON THE SCREEN") }
        var all: [UIGestureRecognizer] = window.gestureRecognizers ?? []
        var up: UIView? = web
        while let one = up, one !== window { all += one.gestureRecognizers ?? []; up = one.superview }
        for g in all where !watched.contains(ObjectIdentifier(g)) {
            watched.insert(ObjectIdentifier(g)); g.addTarget(self, action: #selector(noticed(_:)))
            seen.append("has " + String(describing: type(of: g)) + (g.isEnabled ? "" : " (off)"))
        }
        label.accessibilityLabel = "TIMES " + times.joined(separator: " ") + " GESTURES canGoBack=" + String(web.canGoBack) + " behind=" + String(web.backForwardList.backList.count) + " " + seen.suffix(30).joined(separator: "; ")
    }
    @objc private func noticed(_ g: UIGestureRecognizer) { seen.append(String(describing: type(of: g)) + " " + String(g.state.rawValue)) }
}
#endif
