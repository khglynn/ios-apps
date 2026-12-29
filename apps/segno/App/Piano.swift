import CoreAudioKit
import CoreMIDI
import UIKit
import WebKit

enum AppFeatures {
    #if DEBUG
    @MainActor static let all: [Feature] = [Piano(), MadeUp()]
    #else
    @MainActor static let all: [Feature] = [Piano()]
    #endif
}

/// A digital piano, by cable or Bluetooth. The page asks for one the way it would in a computer's browser (piano.js, beside this), and
/// says two things to the app:
///
///     {piano: "who"}     what's there? Sent by piano.js as each page opens
///     {piano: "find"}    somebody wants to connect one, and none is there: Apple's own list of the Bluetooth ones nearby
///
/// The app answers with two events: `pianos`, `{here: [{id, name}]}`, and `piano-keys`, `{id, keys: [[status, key, how hard]]}`, as MIDI
/// writes them. From iOS 16, one picked from the list comes back by itself when it's switched on, if the piano can pair, says Apple
/// (developer.apple.com/documentation/coremidi/midi-bluetooth). One that can't is picked again each time.
@MainActor final class Piano: Feature {
    private var client = MIDIClientRef(), port = MIDIPortRef()
    private var here: [MIDIEndpointRef: String] = [:]
    private var quiet: Task<Void, Never>?

    func start() {
        MIDIClientCreateWithBlock("Segno" as CFString, &client) { @Sendable [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.look() } }
        }
        // iOS calls this off the main thread, and as the key goes down.
        MIDIInputPortCreateWithProtocol(client, "Keys" as CFString, ._1_0, &port) { @Sendable [weak self] events, from in
            let keys = Self.keys(events), piano = MIDIEndpointRef(UInt(bitPattern: from))
            if !keys.isEmpty { DispatchQueue.main.async { MainActor.assumeIsolated { self?.played(keys, on: piano) } } }
        }
        // One plugged in while the app was away.
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.look() }
        }
        look()
    }
    func opened(_ web: WKWebView) {
        guard let file = Bundle.main.url(forResource: "piano", withExtension: "js"), let script = try? String(contentsOf: file, encoding: .utf8) else { return }
        web.configuration.userContentController.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }
    func hear(_ message: [String: Any]) {
        switch message["piano"] as? String {
        case "who": tell()
        case "find": find()
        default: break
        }
    }

    private func look() {
        var now: [MIDIEndpointRef: String] = [:]
        for i in 0..<MIDIGetNumberOfSources() {
            let one = MIDIGetSource(i)
            var off: Int32 = 0, name: Unmanaged<CFString>?, driver: Unmanaged<CFString>?
            MIDIObjectGetIntegerProperty(one, kMIDIPropertyOffline, &off)
            MIDIObjectGetStringProperty(one, kMIDIPropertyDisplayName, &name)
            MIDIObjectGetStringProperty(one, kMIDIPropertyDriverOwner, &driver)
            let called = (name?.takeRetainedValue() as String?) ?? "Digital piano"
            // Nobody plays these two: how a phone lends its own sound to a Mac it's plugged into, and its line to others on the wifi.
            let network = (driver?.takeRetainedValue() as String?) == "com.apple.AppleMIDIRTPDriver"
            if one != 0, off == 0, !called.hasPrefix("IDAM"), !network { now[one] = called }
        }
        guard now != here else { return }
        for gone in here.keys where now[gone] == nil { MIDIPortDisconnectSource(port, gone) }
        for new in now.keys where here[new] == nil { MIDIPortConnectSource(port, new, UnsafeMutableRawPointer(bitPattern: UInt(new))) }
        let first = here.isEmpty
        here = now
        tell()
        if first, let list = finding { list.dismiss(animated: true) }
    }
    private func tell() {
        Page.tell("pianos", ["here": here.sorted { $0.key < $1.key }.map { ["id": "\($0.key)", "name": $0.value] }])
    }

    private func played(_ keys: [[Int]], on piano: MIDIEndpointRef) {
        Page.tell("piano-keys", ["id": "\(piano)", "keys": keys])
        // A phone on a music stand isn't touched for minutes on end, and mustn't go dark. Ten minutes after the last note it may.
        UIApplication.shared.isIdleTimerDisabled = true
        quiet?.cancel()
        quiet = Task {
            try? await Task.sleep(for: .seconds(600))
            if !Task.isCancelled { UIApplication.shared.isIdleTimerDisabled = false }
        }
    }
    /// The keys and pedals in what iOS hands over, as the three numbers MIDI has for each. A piano sends other things as well, like a clock.
    nonisolated private static func keys(_ events: UnsafePointer<MIDIEventList>) -> [[Int]] {
        var keys: [[Int]] = []
        for packet in events.unsafeSequence() {
            let words = Array(packet.words())
            var i = 0
            while i < words.count {
                let kind = Int(words[i] >> 28)
                if kind == 2 { keys.append([16, 8, 0].map { Int(words[i] >> $0 & 0xff) }) }
                i += [1, 1, 1, 2, 2, 4, 1, 1, 2, 2, 2, 3, 3, 4, 4, 4][kind]      // how long each kind of message is
            }
        }
        return keys
    }

    private weak var finding: UIViewController?
    private func find() {
        guard finding == nil, let screen = Page.web?.window?.rootViewController else { return }
        let list = CABTMIDICentralViewController()
        list.loadViewIfNeeded()                                   // it names itself "Bluetooth MIDI Devices" as it loads
        list.title = "Bluetooth pianos"
        list.navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak list] _ in list?.dismiss(animated: true) })
        let sheet = UINavigationController(rootViewController: list)
        sheet.sheetPresentationController?.detents = [.medium(), .large()]
        sheet.sheetPresentationController?.prefersGrabberVisible = true
        screen.present(sheet, animated: true)
        finding = sheet
    }
}
