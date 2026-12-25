import Foundation

/// The question so far, put together from what the phone's speech recognition says. It says the whole thing again each time, better,
/// but after a pause it can start over with only the newest words (developers report it on iOS 17 and 18 with recognition on the
/// phone: developer.apple.com/forums/thread/731761). Someone who stops to think would watch the start of their question go.
///
/// So after a pause, words that don't carry on from the last ones are taken as more, not as a better version. Foundation only, so
/// kit/test/spoken can run it on any Mac.
struct Spoken {
    /// This long with nothing new is a pause. While someone is talking, the words come several times a second.
    static let pause: TimeInterval = 1
    private var before = "", last = "", at: TimeInterval = 0
    var words: String { [before, last].filter { !$0.isEmpty }.joined(separator: " ") }

    /// `talking` is false once the microphone is off: what comes then is a better version of what's here, never more.
    mutating func hear(_ new: String, at now: TimeInterval, talking: Bool) {
        guard !new.isEmpty else { return }
        defer { last = new; at = now }
        // It had the start all along.
        if !before.isEmpty, Self.letters(new).count >= Self.letters(before).count, Self.carriesOn(from: before, to: new) { before = ""; return }
        if talking, now - at >= Self.pause, !last.isEmpty, !Self.carriesOn(from: last, to: new) { before = words }
    }

    /// Whether `new` is `old` again, said better or with more after it. Only letters and numbers count.
    private static func carriesOn(from old: String, to new: String) -> Bool {
        let old = letters(old), new = letters(new), same = zip(old, new).prefix { $0 == $1 }.count
        // Only the first few words of it: another sentence that begins alike.
        if new.count * 2 < old.count, same == new.count { return false }
        return same * 2 >= min(old.count, new.count)
    }
    private static func letters(_ text: String) -> [Character] { Array(text.lowercased().filter { $0.isLetter || $0.isNumber }) }
}
