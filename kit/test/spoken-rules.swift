import Foundation

/* What Apple's speech recognition says, as it says it, and the question that comes out. Run by kit/test/spoken. */

var failed = 0
/// Each step: how long since the last one, and what it says now. `off`: the microphone is off from there on.
func check(_ name: String, _ steps: [(TimeInterval, String)], off: Int = .max, is want: String) {
    var spoken = Spoken(), now: TimeInterval = 1000
    for (at, (wait, words)) in steps.enumerated() { now += wait; spoken.hear(words, at: now, talking: at < off) }
    let ok = spoken.words == want
    print("\(ok ? "PASS" : "FAIL")  \(name)\(ok ? "" : "  (\(spoken.words))")")
    if !ok { failed += 1 }
}

@main struct Run {
    static func main() {
        check("each time it says more, that's the question", [(0, "Is"), (0.2, "Is it"), (0.3, "Is it true")], is: "Is it true")
        check("it changes its mind about a word while they talk", [(0, "Wreck a nice"), (0.3, "Recognize"), (0.3, "Recognize speech")], is: "Recognize speech")
        check("a pause, and it remembers the start", [(0, "Is it true"), (2, "Is it true that soap"), (0.2, "Is it true that soap hurts iron")], is: "Is it true that soap hurts iron")
        check("a pause, and it starts over: the start is kept", [(0, "I have a new pan"), (2, "Can"), (0.2, "Can I"), (0.2, "Can I use soap")], is: "I have a new pan Can I use soap")
        check("two pauses", [(0, "I have a pan"), (1.5, "It’s new"), (1.5, "Can"), (0.2, "Can I use soap")], is: "I have a pan It’s new Can I use soap")
        check("it starts over with the same first word", [(0, "The pan is really old"), (2, "The"), (0.2, "The soap is new")], is: "The pan is really old The soap is new")
        check("a tidier version after a pause isn’t more", [(0, "how much is two hundred dollars"), (1.4, "How much is $200?")], is: "How much is $200?")
        check("nor is one with a mark at the end", [(0, "Is it true"), (1.4, "Is it true?")], is: "Is it true?")
        check("a word near the start put right after a pause isn’t more", [(0, "Their going to raise"), (1.4, "They’re going to raise my rent")], is: "They’re going to raise my rent")
        check("nor a number", [(0, "Is four hours"), (1.4, "Is 4 hours enough for Marfa")], is: "Is 4 hours enough for Marfa")
        check("a short start is kept too", [(0, "Is it"), (2, "true"), (0.2, "true that soap hurts iron")], is: "Is it true that soap hurts iron")
        check("the last words, once the microphone is off, are a better version", [(0, "Eye scream"), (1.2, "Ice cream")], off: 1, is: "Ice cream")
        check("and if they’re the whole question after all, it isn’t said twice", [(0, "I have a new pan"), (2, "Can I use soap"), (1.4, "I have a new pan. Can I use soap?")], off: 2, is: "I have a new pan. Can I use soap?")
        check("or only the newest part, the start stays", [(0, "I have a new pan"), (2, "Can I use soap"), (1.4, "Can I use soap?")], off: 2, is: "I have a new pan Can I use soap?")
        check("a language with no spaces", [(0, "猫は"), (1.5, "猫は好き"), (1.5, "犬も"), (0.2, "犬も好き")], is: "猫は好き 犬も好き")
        check("nothing said changes nothing", [(0, "Is it true"), (2, "")], is: "Is it true")
        print(failed == 0 ? "spoken: every check passed" : "spoken: \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
