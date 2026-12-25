import UIKit
import WebKit

enum AppFeatures { @MainActor static let all: [Feature] = [OnThisPhone(), Copies()] }

/// What someone says about their gut stays on their phone. Apple's rules keep health information out of iCloud (App Review 5.1.3),
/// and a phone's backup goes there, so everything this app writes down is kept out of the backup too. The page says so, but only
/// once this has looked: `{phone: true}` is answered with the event `kevinhg:phone`, `{ backedUp }`.
@MainActor private struct OnThisPhone: Feature {
    /// Where the web view keeps what the page saves, and where the kit keeps its spare copy of it (Carried.swift).
    private static let folders: [URL] = {
        let files = FileManager.default
        return [files.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("WebKit", isDirectory: true),
                files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]]
    }()

    /// A folder left out takes everything in it along, whatever is written there later. So this comes before the first page does.
    func start() {
        var out = URLResourceValues()
        out.isExcludedFromBackup = true
        for var folder in Self.folders {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? folder.setResourceValues(out)
        }
    }
    func hear(_ message: [String: Any]) {
        guard message["phone"] != nil else { return }
        let out = Self.folders.allSatisfy { folder in
            var fresh = folder
            fresh.removeAllCachedResourceValues()
            return (try? fresh.resourceValues(forKeys: [.isExcludedFromBackupKey]))?.isExcludedFromBackup == true
        }
        Page.tell("kevinhg:phone", ["backedUp": !out])
    }
}

/// `{copy: {name, text}}`: the phone's own share sheet with that file in it, so a copy goes where they put it and nowhere else.
/// `kevinhg:copy` says whether it went anywhere, `{ done }`.
@MainActor private final class Copies: Feature {
    func hear(_ message: [String: Any]) {
        guard let copy = message["copy"] as? [String: Any], let name = copy["name"] as? String, let text = copy["text"] as? String else { return }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("copy", isDirectory: true)
        // Only a plain file name: it's the page's word for it.
        let file = folder.appendingPathComponent((name as NSString).lastPathComponent)
        let clear = { try? FileManager.default.removeItem(at: folder) }
        _ = clear()
        guard let screen = Page.screen, screen.presentedViewController == nil,
              (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil,
              (try? Data(text.utf8).write(to: file, options: [.atomic, .completeFileProtection])) != nil else { return Page.tell("kevinhg:copy", ["done": false]) }
        let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, done, _, _ in
            _ = clear()
            Page.tell("kevinhg:copy", ["done": done])
        }
        screen.present(sheet, animated: true)
    }
}

/// The page, for saying something back to it.
@MainActor private enum Page {
    static var screen: UIViewController? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
    }
    static func tell(_ event: String, _ detail: [String: Any]) {
        guard let web = screen?.view.subviews.compactMap({ $0 as? WKWebView }).first else { return }
        web.callAsyncJavaScript("window.dispatchEvent(new CustomEvent(event, { detail }))", arguments: ["event": event, "detail": detail], in: nil, in: .page)
    }
}
