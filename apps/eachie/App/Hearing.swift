import AVFoundation
import Speech
import UIKit

/// A question asked out loud, written down as it's said. Apple's own speech recognition does it, on the phone where the phone can,
/// so no recording goes to Eachie. The page hears about it in the window event `kevinhg:heard`: `{words}` as they come, `{done: true}`
/// at the end, and `{done: true, trouble: "denied" | "none"}` when it couldn't listen.
@MainActor final class Hearing: Feature {
    /// This long with nothing new said, and they've finished. Longer to begin with, while they think.
    private static let pause: Duration = .seconds(2.5), start: Duration = .seconds(8)

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var quiet: Task<Void, Never>?
    /// Any words yet, this time.
    private var heard = false
    /// Goes up each time, so the last words of one question can't land in the next.
    private var turn = 0

    func start() {
        // A call, Siri or another app takes the microphone, or this one is put away: that's the end of the question.
        for name in [AVAudioSession.interruptionNotification, UIApplication.didEnterBackgroundNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.finish() } }
        }
    }
    func hear(_ message: [String: Any]) {
        guard let on = message["listen"] as? Bool else { return }
        if !on { return finish() }
        guard request == nil else { return }
        turn += 1
        let mine = turn
        Task {
            guard await Self.allowed() else { return tell(["done": true, "trouble": "denied"]) }
            // They may have changed their mind while iOS was asking.
            if mine == turn { listen(mine) }
        }
    }

    private static func allowed() async -> Bool {
        let speech = await withCheckedContinuation { said in SFSpeechRecognizer.requestAuthorization { said.resume(returning: $0 == .authorized) } }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    private func listen(_ mine: Int) {
        guard let recognizer = SFSpeechRecognizer() ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US")), recognizer.isAvailable else { return none() }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            let format = engine.inputNode.outputFormat(forBus: 0)
            // A phone with no microphone to give (the Simulator is one) has a format of nothing, and a tap on that crashes.
            guard format.sampleRate > 0, format.channelCount > 0 else { return none() }
            engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak request] sound, _ in request?.append(sound) }
            engine.prepare()
            try engine.start()
        } catch { return none() }
        self.request = request
        heard = false
        waitFor(Self.start, mine)
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let words = result?.bestTranscription.formattedString, over = result?.isFinal == true || error != nil
            Task { @MainActor in
                guard let self, mine == self.turn else { return }
                if let words, !words.isEmpty { self.heard = true; self.tell(["words": words]); if self.request != nil { self.waitFor(Self.pause, mine) } }
                guard over else { return }
                // It gave up while they could still have been talking, so they're told. Silence isn't that: `finish` ends those.
                let gaveUp = self.request != nil && !self.heard
                self.stop()
                self.turn += 1
                self.tell(gaveUp ? ["done": true, "trouble": "none"] : ["done": true])
            }
        }
    }
    private func waitFor(_ time: Duration, _ mine: Int) {
        quiet?.cancel()
        quiet = Task { try? await Task.sleep(for: time); if !Task.isCancelled, mine == turn { finish() } }
    }

    /// The microphone goes off now. The last words can take a moment more, and `done` comes after them.
    private func finish() {
        guard request != nil else {
            // Not listening yet: iOS is still asking, or nothing had begun. The page is told all the same, or it waits for ever.
            turn += 1
            return tell(["done": true])
        }
        let mine = turn
        stop()
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard mine == turn else { return }
            task?.cancel()
            turn += 1
            tell(["done": true])
        }
    }
    private func stop() {
        quiet?.cancel()
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        request = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    private func none() {
        engine.inputNode.removeTap(onBus: 0)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        tell(["done": true, "trouble": "none"])
    }
    private func tell(_ detail: [String: Any]) { Page.tell("kevinhg:heard", detail) }
}
