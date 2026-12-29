#if DEBUG
import CoreMIDI
import UIKit
import WebKit

/// Somebody at a digital piano, for the Simulator check, which has neither. Only a debug build has this, and only when the check asks for it
/// (SEGNO_PIANO): nothing of it is in a build anyone installs.
///
/// The piano is a MIDI instrument like any other, so the app finds it and hears it the way it would a real one. Whoever plays it reads the
/// page as a person does: they press the keys that are lit, and wait for the next.
@MainActor final class MadeUp: Feature {
    private var client = MIDIClientRef(), piano = MIDIEndpointRef()

    func hear(_ message: [String: Any]) {}
    func start() {
        let asked = ProcessInfo.processInfo.environment["SEGNO_PIANO"]
        // What the page says when somebody picks a digital piano and none is there.
        if asked == "find" {
            Task {
                try? await Task.sleep(for: .seconds(12))
                _ = try? await Page.web?.callAsyncJavaScript("webkit.messageHandlers.kevinhg.postMessage({ piano: 'find' })", contentWorld: .page)
            }
        }
        guard let steps = asked.flatMap(Int.init) else { return }
        Task {
            try? await Task.sleep(for: .seconds(12))
            MIDIClientCreate("Somebody" as CFString, nil, nil, &client)
            let made = MIDISourceCreateWithProtocol(client, "Digital Piano" as CFString, ._1_0, &piano)
            guard made == noErr else { return say("This Simulator wouldn’t make a piano: \(made)") }
            var played = 0
            while played < steps {
                try? await Task.sleep(for: .milliseconds(350))
                guard let lit = try? await Page.web?.callAsyncJavaScript("return [...document.querySelectorAll('#keys .want')].map((key) => +key.dataset.m)", contentWorld: .page) as? [Int], !lit.isEmpty else { continue }
                for key in lit { press(0x90, key, 80); try? await Task.sleep(for: .milliseconds(25)) }
                try? await Task.sleep(for: .milliseconds(140))
                for key in lit { press(0x80, key, 0) }
                played += 1
            }
        }
    }
    private func say(_ trouble: String) {
        Page.web?.window?.rootViewController?.present(UIAlertController(title: trouble, message: nil, preferredStyle: .alert), animated: true)
    }
    private func press(_ what: UInt32, _ key: Int, _ hard: UInt32) {
        var list = MIDIEventList(), word = 0x2000_0000 | what << 16 | UInt32(key) << 8 | hard
        let first = MIDIEventListInit(&list, ._1_0)
        _ = MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, first, 0, 1, &word)
        MIDIReceivedEventList(piano, &list)
    }
}
#endif
