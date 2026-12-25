import UIKit

/// What Eachie does that her page can't. The page (iphone/phone.ts in khglynn/eachie) asks with:
///
///     {listen: true}, {listen: false}   hear a question, and stop (Hearing.swift)
///     {share: "text"}                   the phone's own share sheet
///     {awake: true}, {awake: false}     don't lock while someone is watching the answers come in
///     {settings: true}                  this app's page in Settings, where the microphone is turned back on
enum AppFeatures {
    #if DEBUG
    @MainActor static let all: [Feature] = [Hearing(), Sharing(), Awake(), SettingsPage(), MadeUp(), Watching()]
    #else
    @MainActor static let all: [Feature] = [Hearing(), Sharing(), Awake(), SettingsPage()]
    #endif
}

private struct Sharing: Feature {
    func hear(_ message: [String: Any]) {
        guard let text = message["share"] as? String, !text.isEmpty, let web = Page.web, let screen = web.window?.rootViewController, screen.presentedViewController == nil else { return }
        screen.present(UIActivityViewController(activityItems: [text], applicationActivities: nil), animated: true)
    }
}

private struct Awake: Feature {
    func hear(_ message: [String: Any]) {
        if let on = message["awake"] as? Bool { UIApplication.shared.isIdleTimerDisabled = on }
    }
}

private struct SettingsPage: Feature {
    func hear(_ message: [String: Any]) {
        if message["settings"] != nil, let page = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(page) }
    }
}
