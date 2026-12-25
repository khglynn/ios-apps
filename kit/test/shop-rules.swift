import Foundation

/* The shop's rules, on a Mac, against a made-up Apple. Run by kit/test/shop. */

var failed = 0
func check(_ name: String, _ ok: Bool, _ more: String = "") {
    print("\(ok ? "PASS" : "FAIL")  \(name)\(ok || more.isEmpty ? "" : "  (\(more))")")
    if !ok { failed += 1 }
}
let base = FileManager.default.temporaryDirectory.appendingPathComponent("shop-\(UUID().uuidString)", isDirectory: true)
let day: TimeInterval = 86_400
let list = #"{"sheet":{"button":"Tip","title":"A tip","words":"Hello.","line":"Thank you.","privacy":"https://site.test/privacy"},"products":[{"id":"small","kind":"monthly","name":"Small"},{"id":"big","kind":"monthly","name":"Big"}]}"#

/// One person's phone: the shop, the Apple behind it, and what the page was told.
@MainActor final class Phone {
    let apple: MadeUpApple, file: URL
    var shop: Shop!, said: [[String: Any]] = []
    init(_ name: String, apple: MadeUpApple? = nil) {
        self.apple = apple ?? MadeUpApple(["small": ("$1.11", true), "big": ("$3.33", true)])
        file = base.appendingPathComponent(name).appendingPathComponent("shop.json")
        launch()
    }
    /// The app opens afresh: a new shop, with what the last one wrote down.
    func launch() {
        shop?.stop()
        said = []
        shop = Shop(products: Data(list.utf8), till: apple, file: file, now: { [apple] in apple.time })!
        shop.say = { [unowned self] in said.append($0) }
        shop.start()
    }
    func settle() async { for _ in 0..<50 { await Task.yield() } }
    /// Ask, and hear the last thing said back to that very question.
    @discardableResult func ask(_ what: String, _ id: String? = nil) async -> String {
        await settle()                                     // on a phone the app has long been up by the time a page asks
        let number = Int.random(in: 1...1_000_000_000)
        var message: [String: Any] = ["do": what, "ask": number]
        message["id"] = id
        await shop.hear(message)
        let last = said.last { $0["ask"] as? Int == number }
        await settle()
        return last.map { [$0["answer"] as? String, $0["why"] as? String].compactMap { $0 }.joined(separator: " ") } ?? "silence"
    }
    func item(_ id: String) -> [String: Any] { (said.last?["items"] as? [[String: Any]])?.first { $0["id"] as? String == id } ?? [:] }
    var on: [String: Any]? { said.last?["monthly"] as? [String: Any] }
    var until: Double? { on?["until"] as? Double }
    var news: [String] { said.filter { $0["did"] as? String == "news" }.map { "\($0["answer"]!) \($0["id"]!)" } }
    var paid: Int { apple.sheets.filter { !["password", "manage"].contains($0) }.count }
    var allFinished: Bool { !apple.made.isEmpty && apple.made.allSatisfy(\.finished) }
}
func at(_ date: Date) -> Double { date.timeIntervalSince1970 * 1000 }

@main struct Run {
    @MainActor static func main() async {
        await looking(); await buying(); await aLife(); await changing(); await notBuying(); await hostile(); await elsewhere(); await refunds(); await remembering(); await restoring()
        try? FileManager.default.removeItem(at: base)
        print(failed == 0 ? "shop: every check passed" : "shop: \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }

    @MainActor static func looking() async {
        let p = Phone("look")
        check("look: answers at once, then with Apple's prices", await p.ask("look") == "prices" && p.said.map { $0["answer"] as! String } == ["here", "prices"])
        check("a price and a name are Apple's, never the file's", p.item("small")["price"] as? String == "$1.11" && p.item("small")["name"] as? String == "Apple's name")
        let words = p.said.last?["sheet"] as? [String: String]
        check("the sheet's words come from the app's own file", words?["title"] == "A tip" && words?["privacy"] == "https://site.test/privacy" && words?["terms"] == nil)
        let q = Phone("look-dark"); q.apple.signal = false
        check("no signal: it says so, with no made-up price", await q.ask("look") == "no-prices" && q.item("big")["price"] == nil && q.item("big")["name"] as? String == "Big")
        q.apple.signal = true; await q.ask("look"); q.apple.signal = false
        check("signal lost later: the prices it had stay", await q.ask("look") == "no-prices" && q.item("small")["price"] as? String == "$1.11")
        let r = Phone("look-off"); r.apple.open = false; await r.ask("look")
        check("purchases turned off on the phone: the page is told", r.said.last?["canBuy"] as? Bool == false)
        let odd = Data(list.replacingOccurrences(of: #""id":"big","kind":"monthly""#, with: #""id":"big","kind":"weekly""#).utf8)
        check("a products.json that isn't whole opens no shop", Shop(products: odd, till: p.apple, file: p.file) == nil)
    }

    @MainActor static func buying() async {
        let p = Phone("buy"); await p.ask("look")
        p.apple.honoured = { [unowned p] _ in (try? String(contentsOf: p.file, encoding: .utf8))?.contains("small") == true }
        let start = p.apple.time
        check("a monthly tip is started", await p.ask("buy", "small") == "bought" && p.on?["id"] as? String == "small" && p.item("small")["owned"] as? Bool == true)
        check("since today, and paid up to a month from now", p.on?["since"] as? Double == at(start) && p.until == at(start + 30 * day))
        check("it was written down before Apple was told it's finished", p.apple.atFinish == [true])
        check("Apple is asked whether it renews, and the page hears", p.on?["renews"] as? Bool == true && p.news == ["changed small"], "\(p.news)")
        let same = await p.ask("buy", "small"), other = await p.ask("buy", "big")
        check("a second one is never sold, whatever the amount", same == "refused owned" && other == "refused owned" && p.paid == 1)
        let q = Phone("buy-unseen")
        check("buying before looking fetches the price first", await q.ask("buy", "small") == "bought")
        // The folder can't be written, as on a full phone.
        let r = Phone("full")
        try! FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        try! Data().write(to: base.appendingPathComponent("full"))
        check("a phone too full to write it down: on now, and not finished, so Apple hands it back", await r.ask("buy", "small") == "bought" && r.on != nil && !r.apple.made[0].finished)
    }

    /// One tip from its first day to its last.
    @MainActor static func aLife() async {
        let p = Phone("life"); await p.ask("look"); await p.ask("buy", "small")
        let start = p.apple.time
        p.apple.time += 30 * day; await p.apple.elsewhere("small"); await p.settle()
        check("the next month's payment: still on, since the first day, and finished", p.on?["since"] as? Double == at(start) && p.until == at(start + 60 * day) && p.allFinished)
        p.said = []; await p.apple.again(0); await p.settle()
        let quiet = p.news.isEmpty; await p.ask("look")
        check("last month's sale heard again changes nothing", quiet && p.until == at(start + 60 * day))
        p.said = []; await p.apple.change(renews: true, next: "big"); await p.settle()
        check("they pick another amount for next month: the page hears", p.news == ["changed small"] && p.on?["next"] as? String == "big", "\(p.news)")
        await p.apple.change(renews: false); await p.settle()
        check("they stop it: on until the day it's paid up to, and it says it won't renew", p.on?["renews"] as? Bool == false && p.on?["next"] == nil)
        p.said = []; await p.apple.again(1); await p.settle(); await p.ask("look")
        check("this month's sale heard again doesn't undo that", p.on?["renews"] as? Bool == false && p.news.isEmpty)
        p.apple.time += 29 * day; await p.ask("look")
        check("the day before, still on", p.on != nil)
        p.apple.time += 2 * day; await p.ask("look")
        check("the day after, off, and nothing's said about it", p.on == nil && p.news.isEmpty && p.item("small")["owned"] as? Bool == false)
        check("so it can be started again", await p.ask("buy", "big") == "bought" && p.on?["id"] as? String == "big")
    }

    @MainActor static func changing() async {
        let m = Phone("manage"); await m.ask("look"); await m.ask("buy", "small")
        m.apple.next = [.hold]
        let managing = Task { await m.ask("manage") }; await m.apple.sheetIsUp()
        let buying = await m.ask("buy", "big"), again = await m.ask("manage")
        check("one sheet at a time, Apple's own included", buying == "refused busy" && again == "refused busy")
        m.apple.renews = false; m.apple.letGo()
        check("change or stop: Apple's sheet, and what they did there shows when it closes", await managing.value == "managed" && m.on?["renews"] as? Bool == false && m.apple.sheets == ["small", "manage"])
        await m.ask("manage"); await m.ask("manage")
        check("a page that keeps opening it is stopped", await m.ask("manage") == "refused wait" && m.apple.sheets.count == 4)
        // The next month comes, and they stop it while Apple is still answering about that. The older answer lands first.
        let s = Phone("stop-meanwhile"); await s.ask("look"); await s.ask("buy", "small"); s.apple.time += 30 * day; s.apple.slow = true
        await s.apple.elsewhere("small"); await s.apple.sheetIsUp(); s.apple.slow = true
        let stopping = Task { await s.apple.change(renews: false) }; await s.apple.sheetIsUp(2)
        s.apple.letGo(); await s.settle(); s.apple.letGo(); await stopping.value; await s.settle()
        check("stopped while Apple was answering about something else: the page hears it's stopped", s.on?["renews"] as? Bool == false, "\(s.news)")
        // Moving up: the bigger one starts at once, and Apple marks the smaller month as moved up from.
        m.apple.time += 61; m.apple.renews = true; m.apple.made[0].until = nil; await m.apple.elsewhere("big"); await m.apple.again(0); await m.settle()
        check("they move up: the bigger one is on, and the month they moved up from doesn't come back", m.on?["id"] as? String == "big" && m.on?["renews"] as? Bool == true)
    }

    @MainActor static func notBuying() async {
        let p = Phone("not"); await p.ask("look")
        p.apple.next = [.close]
        check("they close Apple's sheet", await p.ask("buy", "small") == "closed" && p.on == nil)
        p.apple.next = [.wait]
        check("a parent has to say yes: not on yet", await p.ask("buy", "small") == "waiting" && p.on == nil && p.apple.made.isEmpty)
        await p.apple.elsewhere("small"); await p.settle()
        check("the parent says yes: it's on, and the page hears", p.on != nil && p.news.first == "came small" && p.allFinished, "\(p.news)")
        let q = Phone("not-working"); await q.ask("look"); q.apple.next = [.unsure]
        check("Apple's signature doesn't check out: not on", await q.ask("buy", "small") == "failed unsure" && q.on == nil)
        q.apple.next = [.throwing(.signal)]
        check("the signal goes in the middle", await q.ask("buy", "small") == "failed signal" && q.on == nil)
        q.apple.time += 61; q.apple.next = [.throwing(.off)]
        check("Apple won't let this person buy", await q.ask("buy", "small") == "refused off")
        q.apple.next = [.throwing(.other)]
        check("Apple breaks", await q.ask("buy", "small") == "failed apple")
        q.apple.open = false; q.apple.time += 61
        let before = q.paid
        check("purchases turned off: Apple isn't asked", await q.ask("buy", "small") == "refused off" && q.paid == before)
        let d = Phone("not-dark"); d.apple.signal = false
        check("no signal from the start: Apple isn't asked", await d.ask("buy", "small") == "failed signal" && d.paid == 0)
        // The sale lands by the other door while the sheet is still up, and then the sheet says it failed.
        let r = Phone("not-crossed"); await r.ask("look"); r.apple.next = [.hold]
        let asking = Task { await r.ask("buy", "small") }; await r.apple.sheetIsUp()
        await r.apple.elsewhere("small"); r.apple.letGo()
        let said = await asking.value
        check("a sale that lands while its sheet says no is still a yes, said once", said == "bought" && !r.news.contains("came small") && r.allFinished, said)
        // An old month's sale does the same, and that's no yes.
        let o = Phone("not-old"); await o.ask("look"); let old = o.apple.make("small"); o.apple.time += 40 * day; o.apple.next = [.hold]
        let closing = Task { await o.ask("buy", "small") }; await o.apple.sheetIsUp()
        await o.apple.again(old); o.apple.letGo()
        let answer = await closing.value
        check("a month that's long over lands while they close the sheet: nothing was bought", answer == "closed" && o.on == nil && o.allFinished, answer)
    }

    @MainActor static func hostile() async {
        let p = Phone("hostile"); await p.ask("look")
        check("something that isn't for sale here", await p.ask("buy", "com.someone.else") == "refused unknown" && p.paid == 0)
        check("no id at all", await p.ask("buy") == "refused unknown" && p.paid == 0)
        for wrong: [String: Any] in [["do": 7], [:], ["do": ["buy"]], ["do": "buy", "id": ["small"]], ["do": "buy", "id": 7, "ask": "x"]] { await p.shop.hear(wrong) }
        check("messages that make no sense do nothing", p.paid == 0)
        for door in ["finish", "own", "grant", "refund", "honoured"] { check("there's no such request as \(door)", await p.ask(door, "small") == "refused unknown") }
        check("and nothing came of asking", p.on == nil && p.apple.made.isEmpty && !FileManager.default.fileExists(atPath: p.file.path))
        await p.shop.hear(["do": "buy", "id": "small", "quantity": 50, "price": "0.01", "monthly": ["id": "big"]])
        check("extra words don't change what's bought", p.apple.made.map(\.item) == ["small"] && p.paid == 1)

        let q = Phone("nag"); await q.ask("look")
        q.apple.next = Array(repeating: .close, count: 20)
        var answers: [String] = []
        for _ in 0..<10 { answers.append(await q.ask("buy", "small")) }
        check("a page that keeps opening the sheet is stopped after three", q.paid == 3 && answers.last == "refused wait", "\(q.paid)")
        check("restore is stopped with it", await q.ask("restore") == "refused wait" && !q.apple.sheets.contains("password"))
        q.apple.time += 61
        check("a minute later it works again", await q.ask("buy", "small") == "closed")
        q.apple.time -= day
        check("so does a phone whose clock was put back", await q.ask("buy", "small") == "closed")

        // At Apple it was set up as something that renews every week, or not at all.
        let r = Phone("wrong-type", apple: MadeUpApple(["small": ("$1.11", false), "big": ("$3.33", true)])); await r.ask("look")
        check("set up another way at Apple: no price", r.item("small")["price"] == nil && r.item("big")["price"] != nil)
        check("and not sold, even when a page asks", await r.ask("buy", "small") == "refused not-on-sale" && r.paid == 0)
    }

    @MainActor static func elsewhere() async {
        let before = MadeUpApple(["small": ("$1.11", true)]); _ = before.make("small")
        let p = Phone("launch", apple: before); await p.settle()
        check("the app died before finishing: it's done at the next launch", p.allFinished)
        check("nobody is told before a page is there", p.said.isEmpty)
        await p.ask("look")
        check("and the page has it once it is", p.on?["id"] as? String == "small" && p.said.first?["monthly"] != nil)
        let late = MadeUpApple(["small": ("$1.11", true)]); late.deaf = true; _ = late.make("small")
        let l = Phone("launch-late", apple: late); await l.settle()
        check("even if Apple's one telling was missed", l.allFinished)
        let odd = await p.apple.elsewhere("from.a.newer.version"); await p.settle(); await p.ask("look")
        check("something only a newer version sells is left with Apple", !p.apple.made[odd].finished && p.on?["id"] as? String != "from.a.newer.version")
        // Apple can take its time to hear that a sale is finished. Nobody waits for that.
        let s = Phone("stuck"); await s.ask("look"); s.apple.stuck = true
        let paying = Task { await s.ask("buy", "small") }; await s.settle(); await s.settle()
        check("Apple is slow to finish what they bought: they're thanked, and nothing is left busy", s.on != nil && s.said.last { $0["did"] as? String == "buy" }?["answer"] as? String == "bought", s.news.joined(separator: ", "))
        paying.cancel()
        let w = Phone("stuck-elsewhere"); await w.ask("look"); w.apple.stuck = true
        let coming = Task { await w.apple.elsewhere("small") }; await w.settle(); await w.settle()
        check("nor what came from somewhere else", w.on != nil && w.news.contains("came small"), "\(w.news)")
        coming.cancel()
        let q = Phone("new-phone", apple: MadeUpApple(["small": ("$1.11", true)])); _ = q.apple.make("small"); q.apple.made[0].finished = true
        await q.ask("look")
        check("a new phone knows without being asked to restore", q.on?["id"] as? String == "small" && !q.apple.sheets.contains("password"))
    }

    @MainActor static func refunds() async {
        let p = Phone("refund"); await p.ask("look"); await p.ask("buy", "small"); await p.apple.refund(0); await p.settle()
        check("a refund ends it at once, and the page hears", p.on == nil && p.news.last == "gone small" && p.allFinished, "\(p.news)")
        check("they can start again", await p.ask("buy", "big") == "bought" && p.on?["id"] as? String == "big")
        let e = Phone("refund-early"); await e.ask("look"); await e.ask("buy", "small"); e.apple.behind = true
        await e.apple.refund(0); await e.settle()
        check("a refund counts from the moment it's heard, before Apple's list catches up", e.on == nil && e.news.last == "gone small", "\(e.news)")
        let q = Phone("refund-older"); await q.ask("look"); await q.ask("buy", "small"); q.apple.time += 30 * day; await q.apple.elsewhere("small"); await q.settle(); q.said = []
        await q.apple.refund(0); await q.settle(); await q.ask("look")
        check("an earlier month refunded leaves this one on", q.on != nil && !q.news.contains("gone small"), "\(q.news)")
        let m = Phone("refund-meanwhile"); await m.ask("look"); await m.ask("buy", "small"); m.apple.time += 30 * day; await m.apple.elsewhere("small"); await m.settle()
        m.apple.slow = true
        let refunding = Task { await m.apple.refund(0) }; await m.apple.sheetIsUp()
        let second = await m.ask("buy", "big"); m.apple.letGo(); await refunding.value
        check("not even while Apple is answering, so nobody is sold a second one", second == "refused owned" && m.on != nil && m.paid == 1, second)
        let f = Phone("refund-forgetful"); await f.ask("look"); await f.ask("buy", "small"); f.apple.time += 30 * day; await f.apple.elsewhere("small"); await f.settle()
        f.apple.forgetful = true; await f.apple.refund(0); await f.settle(); await f.ask("look")
        check("nor when Apple's list comes back empty just then", f.on != nil)
        let t = Phone("refund-away"); await t.ask("look"); await t.ask("buy", "small")
        t.apple.made[0].back = true; t.apple.forgetful = true; t.launch(); await t.ask("look")
        check("refunded while the app was closed: off at the next look", t.on == nil)
        // Apple was asked what's on, the refund came, and then the old answer arrived.
        let r = Phone("refund-race"); await r.ask("look"); await r.ask("buy", "small"); r.apple.slow = true
        let looking = Task { await r.ask("look") }; await r.apple.sheetIsUp()
        await r.apple.refund(0); r.apple.letGo(); _ = await looking.value
        check("an answer from before the refund doesn't bring it back", r.on == nil)
        let a = MadeUpApple(["small": ("$1.11", true)]); _ = a.make("small"); a.made[0].finished = true; a.slow = true
        let n = Phone("refund-new-phone", apple: a); await a.sheetIsUp(); await a.refund(0); a.letGo(); await n.settle(); await n.ask("look")
        check("nor on a phone that had never heard of it", n.said.first?["monthly"] == nil)
    }

    @MainActor static func remembering() async {
        let q = Phone("remember"); await q.ask("look"); await q.ask("buy", "small")
        q.apple.forgetful = true; q.apple.signal = false; q.apple.time += 20 * day; q.launch(); await q.ask("look")
        check("no signal, and Apple's list comes back empty: still on, from the first word", q.on != nil && q.said.first?["monthly"] != nil)
        q.apple.time += 11 * day; q.launch(); await q.shop.hear(["do": "look"])      // before Apple has said anything
        check("but not past the day it was paid up to, not even in its first word", q.on == nil && q.said.first?["monthly"] == nil)
        q.apple.time -= 11 * day; q.apple.forgetful = false; q.apple.signal = true
        try! Data("not json".utf8).write(to: q.file); q.launch(); await q.ask("look")
        check("what the phone wrote down is spoiled: Apple's list puts it right", q.on != nil)
    }

    @MainActor static func restoring() async {
        let p = Phone("restore"); _ = p.apple.make("small"); p.apple.made[0].finished = true; p.apple.forgetful = true
        await p.ask("look")
        check("not showing", p.on == nil)
        check("restore brings it back", await p.ask("restore") == "restored" && p.on != nil)
        p.apple.next = [.throwing(.closed)]
        check("they close the password box", await p.ask("restore") == "closed")
        p.apple.time += 61; p.apple.next = [.throwing(.signal)]
        check("no signal", await p.ask("restore") == "failed signal")
        p.apple.time += 40 * day; let stuck = p.apple.make("big")
        check("restore finishes a sale that got stuck", await p.ask("restore") == "restored" && p.apple.made[stuck].finished && p.on?["id"] as? String == "big")
    }
}
