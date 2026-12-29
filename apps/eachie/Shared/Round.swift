import Foundation

/// A question on its way round the eight models, as Eachie's page tells it (iphone/glance.ts in khglynn/eachie). It's what the card on
/// the lock screen and in the Dynamic Island says.
///
/// Never what was asked, or the answer: a question can be private, and anyone can read a lock screen, or the wrist the card buzzes. iOS doesn't tell
/// a card whether the phone is locked. The island opens by itself as the answer lands, and Apple doesn't say whether it can over a lock screen. An app
/// hears of the lock ten seconds late, if it's still running. So iOS isn't handed the words at all.
struct Round: Codable, Hashable {
    var id: String
    /// How each model stands, in the order they go round the web, in the page's words: `wait`, `in`, `yes`, `no`, or `gone` for one that
    /// never answered. `yes` and `no` are the two sides, once it's known who agrees.
    var who: [String]
    /// `asking`, `weaving` (they're all in, and being read), `done` or `lost`, and one of the app's own: `left`, when it can't follow any longer.
    var stage: String

    var waits: Bool { stage == "asking" || stage == "weaving" }
    private func count(_ these: String...) -> Int { who.filter(these.contains).count }

    /// A few letters, for beside the camera.
    var brief: String {
        switch stage {
        case "asking", "weaving": return "\(count("in", "yes", "no")) of \(who.count)"
        case "done": return count("yes") == 0 ? "Ready" : count("no") == 0 ? (count("yes") == 2 ? "Both" : "All \(count("yes"))") : "\(count("yes")) to \(count("no"))"
        case "lost": return "Missed"
        default: return "Open"
        }
    }
    var line: String {
        let numbers = ["None", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight"], word = { (n: Int) in n < numbers.count ? numbers[n] : "\(n)" }, here = count("in", "yes", "no")
        switch stage {
        case "asking": return "\(word(here)) of \(word(who.count).lowercased()) \(here == 1 ? "is" : "are") in"
        case "weaving": return "All in. Reading them now"
        case "done": return count("yes") == 0 ? "Your answer is here" : count("no") == 0 ? (count("yes") == 2 ? "Both agree" : "All \(word(count("yes")).lowercased()) agree") : "\(word(count("yes"))) to \(word(count("no")).lowercased())"
        case "lost": return "Nobody answered. Ask it again"
        default: return "Tap for the answer"
        }
    }
    /// What goes under it.
    var under: String? {
        switch stage {
        case "asking": return "They have your question"
        case "done": return "Tap to read it"
        default: return nil
        }
    }
}

/// What it takes to look a round up on eachie's server once the page is put away: this copy of the app's own made-up number, and whose
/// models the eight are, as [the start of their ids, the name on the answer].
struct Asker: Codable, Hashable { var phone: String, makers: [[String]] }

extension Round {
    /// The round as it is on file: `{finished, result: {responses: [{modelId, success}], synthesis, error}}`. The page reads the same file, by the
    /// same rules, when it's opened again (`ended` in iphone/rounds.ts, `readSplit` in src/lib/phone.ts).
    func after(_ file: [String: Any], makers: [[String]]) -> Round {
        guard let result = file["result"] as? [String: Any], makers.count == who.count else { return self }
        var next = self, answered: [String] = []
        for case let one as [String: Any] in result["responses"] as? [Any] ?? [] {
            guard let id = one["modelId"] as? String, let at = makers.firstIndex(where: { $0.count == 2 && id.hasPrefix($0[0] + "/") }) else { continue }
            next.who[at] = one["success"] as? Bool == true ? "in" : "gone"
            if next.who[at] == "in" { answered.append(makers[at][1]) }
        }
        guard file["finished"] as? Bool == true else { return next }
        next.who = next.who.map { $0 == "wait" ? "gone" : $0 }
        next.stage = answered.isEmpty ? "lost" : "done"
        let said = result["error"] is String ? "" : result["synthesis"] as? String ?? "", marks = CharacterSet(charactersIn: " \t*_`")
        for line in said.split(separator: "\n").map({ $0.trimmingCharacters(in: marks) }) {
            if line.hasPrefix("SPLIT"), let open = line.firstIndex(of: "{"), let sides = try? JSONSerialization.jsonObject(with: Data(line[open...].utf8)) as? [String: Any] {
                let agree = sides["agree"] as? [String] ?? [], differ = sides["differ"] as? [String] ?? [], all = agree + differ
                // It counts only when it adds up: everyone who answered is on one side, and nobody else is.
                guard all.count == answered.count, Set(all) == Set(answered), agree.count > 1, agree.count >= differ.count else { continue }
                for (at, maker) in makers.enumerated() where next.who[at] == "in" { next.who[at] = differ.contains(maker[1]) ? "no" : "yes" }
            }
        }
        return next
    }
}
