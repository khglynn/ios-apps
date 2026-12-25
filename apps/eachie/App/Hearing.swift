import AVFoundation
import Speech
import UIKit

/// A question asked out loud, written down as it's said. Apple's own speech recognition does it, on the phone where the phone can,
/// so no recording goes to Eachie. The page hears about it in the window event `kevinhg:heard`: `{words}` as they come, and one
/// `{done: true}` for every time it asked, with `trouble: "denied"` or `"none"` when it couldn't listen.
@MainActor final class Hearing: Feature {
    /// This long with nothing new said, and they've finished. Longer to begin with, while they think. The last words can take
    /// `after` more to come once the microphone is off.
    private static let pause: Duration = .seconds(2.5), start: Duration = .seconds(8), after: Duration = .seconds(1.5)

    /// One question, from the tap to its last word. Each has an engine of its own: one kept from before a call, or a change of
    /// headphones, can hold on to a microphone that isn't there any more, and that closes the app.
    @MainActor private final class Turn {
        enum Stage { case asking, listening, closing }
        var stage = Stage.asking, spoken = Spoken()
        let engine = AVAudioEngine(), request = SFSpeechAudioBufferRecognitionRequest()
        var task: SFSpeechRecognitionTask?, quiet: Task<Void, Never>?
    }
    private var turn: Turn?

    func start() {
        let center = NotificationCenter.default
        // A call, Siri or another app takes the microphone: what they've said so far is the question.
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let began = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
            if began { MainActor.assumeIsolated { self?.finish() } }
        }
        // Put away, there's no time to wait for the last words.
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let mine = self?.turn { self?.end(mine) } }
        }
    }
    func hear(_ message: [String: Any]) {
        guard let on = message["listen"] as? Bool else { return }
        guard on else { return finish() }
        guard turn == nil else { return }
        let mine = Turn()
        turn = mine
        Task {
            let allowed = await Self.allowed()
            // They may have changed their mind while iOS was asking.
            guard turn === mine else { return }
            if allowed { listen(mine) } else { end(mine, trouble: "denied") }
        }
    }

    /// iOS answers these, and hands over the sound and the words, wherever it likes, so none of them belongs to the main actor.
    nonisolated private static func allowed() async -> Bool {
        let speech = await withCheckedContinuation { said in SFSpeechRecognizer.requestAuthorization { said.resume(returning: $0 == .authorized) } }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }
    nonisolated private static func feed(_ request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock { { sound, _ in request.append(sound) } }
    nonisolated private static func write(_ request: SFSpeechAudioBufferRecognitionRequest, with recognizer: SFSpeechRecognizer, said: @escaping @Sendable (String, Bool) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            let words = result?.bestTranscription.formattedString ?? "", over = result?.isFinal == true || error != nil
            DispatchQueue.main.async { said(words, over) }
        }
    }

    private func listen(_ mine: Turn) {
        guard let recognizer = SFSpeechRecognizer() ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US")), recognizer.isAvailable else { return end(mine, trouble: "none") }
        mine.request.shouldReportPartialResults = true
        mine.request.addsPunctuation = true
        mine.request.taskHint = .dictation
        mine.request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            mine.stage = .listening                      // from here on, ending gives the sound back to whatever was playing
            // A phone with no microphone to give has a format of nothing, and a tap on that closes the app.
            let format = mine.engine.inputNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { return end(mine, trouble: "none") }
            mine.engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: nil, block: Self.feed(mine.request))
            mine.engine.prepare()
            try mine.engine.start()
        } catch { return end(mine, trouble: "none") }
        wait(Self.start, mine)
        mine.task = Self.write(mine.request, with: recognizer) { [weak self] words, over in MainActor.assumeIsolated { self?.said(words, over, mine) } }
    }
    private func said(_ words: String, _ over: Bool, _ mine: Turn) {
        guard turn === mine else { return }
        if !words.isEmpty {
            mine.spoken.hear(words, at: Date.now.timeIntervalSinceReferenceDate, talking: mine.stage == .listening)
            tell(["words": mine.spoken.words])
            if mine.stage == .listening { wait(Self.pause, mine) }
        }
        // It gave up while they could still have been talking, so they're told why it stopped.
        if over { end(mine, trouble: mine.stage == .listening && mine.spoken.words.isEmpty ? "none" : nil) }
    }
    private func wait(_ time: Duration, _ mine: Turn) {
        mine.quiet?.cancel()
        mine.quiet = Task { try? await Task.sleep(for: time); if !Task.isCancelled, turn === mine { finish() } }
    }

    /// They've finished. The microphone goes off now, and the end comes after the last words.
    private func finish() {
        guard let mine = turn, mine.stage != .closing else { return }
        guard mine.stage == .listening else { return end(mine) }
        silence(mine)
        mine.stage = .closing
        Task { try? await Task.sleep(for: Self.after); end(mine) }
    }
    private func end(_ mine: Turn, trouble: String? = nil) {
        guard turn === mine else { return }
        turn = nil
        silence(mine)
        mine.task?.cancel()
        tell(trouble.map { ["done": true, "trouble": $0] } ?? ["done": true])
    }
    private func silence(_ mine: Turn) {
        mine.quiet?.cancel()
        guard mine.stage == .listening else { return }
        mine.engine.stop()
        mine.engine.inputNode.removeTap(onBus: 0)
        mine.request.endAudio()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    private func tell(_ detail: [String: Any]) { Page.tell("kevinhg:heard", detail) }
}
