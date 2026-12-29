import Foundation

/// What Eachie's card says of a question on its way (apps/eachie/Shared/Round.swift). kit/test/round runs it. No question here is anybody's.
@main struct RoundRules {
    static let makers = [["anthropic", "Claude"], ["openai", "GPT"], ["google", "Gemini"], ["x-ai", "Grok"]]
    static var failed = 0
    static func check(_ it: Bool, _ name: String) { print(it ? "PASS " : "FAIL ", name); if !it { failed += 1 } }
    static func round(_ who: [String], _ stage: String = "asking") -> Round { Round(id: "1", question: "Is soap OK?", who: who, stage: stage) }
    static func file(_ ok: [String: Bool], finished: Bool = true, _ synthesis: String = "") -> [String: Any] {
        ["finished": finished, "result": ["responses": ok.map { ["modelId": "\($0.key)/some-model", "success": $0.value] as [String: Any] }, "synthesis": synthesis] as [String: Any]]
    }
    static func main() {
        let asked = round(["in", "wait", "wait", "wait"])
        check(asked.brief == "1 of 4" && asked.line == "One of four is in", "one is in")
        let more = asked.after(file(["anthropic": true, "google": true], finished: false), makers: makers)
        check(more.who == ["in", "wait", "in", "wait"] && more.waits && more.line == "Two of four are in", "on file, another has come in")
        check(round(["in", "in", "in", "in"], "weaving").brief == "4 of 4", "all in, and being read")

        let all = ["anthropic": true, "openai": true, "google": true, "x-ai": true]
        let split = asked.after(file(all, "TL;DR: **Yes**, a drop.\n\nMore.\n\nSPLIT: {\"agree\": [\"Claude\", \"GPT\", \"Gemini\"], \"differ\": [\"Grok\"], \"instead\": \"No.\"}"), makers: makers)
        check(split.who == ["yes", "yes", "yes", "no"] && split.brief == "3 to 1" && split.line == "Three to one", "who agrees")
        check(split.lead == "Yes, a drop." && split.stage == "done", "and the answer in a sentence: \(split.lead ?? "none")")
        check(asked.after(file(all, "**SPLIT:** `{\"agree\": [\"Claude\", \"GPT\", \"Gemini\", \"Grok\"], \"differ\": []}`"), makers: makers).line == "All four agree", "all of them, in the marks a model puts round it")
        for (why, said) in ["one is on neither side": "SPLIT: {\"agree\": [\"Claude\", \"GPT\"], \"differ\": [\"Grok\"]}", "one is on both": "SPLIT: {\"agree\": [\"Claude\", \"GPT\", \"Gemini\", \"Grok\"], \"differ\": [\"Grok\"]}",
                            "the smaller side is called the larger": "SPLIT: {\"agree\": [\"Grok\"], \"differ\": [\"Claude\", \"GPT\", \"Gemini\"]}", "it says none": "SPLIT: none", "it isn't there": "Split: Monday, upper body"] {
            let it = asked.after(file(all, said), makers: makers)
            check(it.who == ["in", "in", "in", "in"] && it.line == "Your answer is here" && it.brief == "Ready", "it doesn't add up, so nobody's counted: \(why)")
        }
        let short = asked.after(file(["anthropic": true, "openai": false, "google": true], "SPLIT: {\"agree\": [\"Claude\", \"Gemini\"]}"), makers: makers)
        check(short.who == ["yes", "gone", "yes", "gone"] && short.line == "Both agree", "two never answered: \(short.line)")
        check(asked.after(file(["anthropic": false]), makers: makers).stage == "lost", "nobody answered")
        for stage in ["asking", "weaving", "done", "lost", "left"] {
            var it = split; it.stage = stage
            check(![it.line, it.quiet ?? ""].contains { $0.contains("soap") || $0.contains("drop") }, "a locked phone doesn't say what was asked, or the answer: \(it.line). \(it.quiet ?? "")")
        }
        let hushed = (try? JSONEncoder().encode(split.hushed)).map { String(decoding: $0, as: UTF8.self) } ?? "soap"
        check(!hushed.contains("soap") && !hushed.contains("drop") && split.hushed.line == split.line, "and once it's locked, iOS isn't even handed them: \(hushed)")
        check(asked.after(["error": "gone"], makers: makers) == asked && asked.after(file(all), makers: []) == asked, "nothing on file changes nothing")
        exit(failed == 0 ? 0 : 1)
    }
}
