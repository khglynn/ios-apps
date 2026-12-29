import Foundation

/// What Lift makes of what its page says about a rest (apps/lift/Shared/Rest.swift). kit/test/rest runs it.
@main struct RestRules {
    static var failed = 0
    static func check(_ it: Bool, _ name: String) { print(it ? "PASS " : "FAIL ", name); if !it { failed += 1 } }
    static func main() {
        let whole: [String: Any] = ["day": "Push, day 1 of 5", "name": "Chest Press", "line": "Set 2 of 3, 8 reps", "from": 1_798_531_128_420, "until": 1_798_531_218_420, "up": false, "light": "#40ff40", "dark": "#0e0014", "art": "push-pull-legs"]
        let rest = Rest(whole)
        check(rest?.day == "Push, day 1 of 5" && rest?.art == "push-pull-legs" && rest?.ends?.timeIntervalSince(rest!.began) == 90, "all of it, as the page says it")
        check(rest.flatMap { try? JSONDecoder().decode(Rest.self, from: JSONEncoder().encode($0)) } == rest, "and the same again once iOS has handed it to the card")
        for left in ["day", "from", "up", "light", "dark", "art"] {
            var some = whole; some[left] = nil
            check(Rest(some)?.ends == rest?.ends && Rest(some)?.name == "Chest Press", "it rings without \(left)")
            some[left] = ["not": "what it was"]
            check(Rest(some)?.ends == rest?.ends, "and with a \(left) it doesn't know")
            for odd in [Double.nan, Double.infinity, Date.now] as [Any] { some[left] = odd; check(Rest(some)?.ends == rest?.ends, "or a \(left) that's \(type(of: odd))") }
        }
        for needed in ["name", "line", "until"] { var some = whole; some[needed] = nil; check(Rest(some) == nil, "there's nothing to ring for without \(needed)") }
        for needed in ["name", "line", "until"] { var some = whole; some[needed] = Double.nan; check(Rest(some) == nil, "or when \(needed) isn't anything") }
        check(Rest(NSNull()) == nil && Rest("over") == nil, "nor when the workout's over")
        var up = whole; up["until"] = 0
        check(Rest(up)?.ends == nil, "nor when no rest is running")
        exit(failed == 0 ? 0 : 1)
    }
}
