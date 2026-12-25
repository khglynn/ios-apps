import Foundation

/* The shop's rules, on a Mac, against a made-up Apple. Run by kit/test/shop. */

var failed = 0
func check(_ name: String, _ ok: Bool, _ more: String = "") {
    print("\(ok ? "PASS" : "FAIL")  \(name)\(ok || more.isEmpty ? "" : "  (\(more))")")
    if !ok { failed += 1 }
}
let base = FileManager.default.temporaryDirectory.appendingPathComponent("shop-\(UUID().uuidString)", isDirectory: true)
let list = Data(#"{"sheet":{"button":"Tip","title":"A tip","words":"Hello.","line":"Thank you.","privacy":"https://site.test/privacy"},"products":[{"id":"small","kind":"monthly","name":"Small"},{"id":"big","kind":"monthly","name":"Big"},{"id":"tip","kind":"tip","name":"A tip","price":"1.11"},{"id":"croc","kind":"forever","name":"Croc","price":"1.11"},{"id":"bull","kind":"forever","name":"Bull","price":"1.11"}]}"#.utf8)

/// One person's phone: the shop, the Apple behind it, and what the page was told.
@MainActor final class Phone {
    static func usual() -> MadeUpApple { MadeUpApple(["small": ("$1.11", .monthly), "big": ("$3.33", .monthly), "tip": ("$1.11", .tip), "croc": ("$1.11", .forever), "bull": ("$1.11", .forever)]) }
    let apple: MadeUpApple, file: URL
    var shop: Shop!, said: [[String: Any]] = []
    init(_ name: String, apple: MadeUpApple? = nil) {
        self.apple = apple ?? Self.usual()
        file = base.appendingPathComponent(name).appendingPathComponent("shop.json")
        launch()
    }
    /// The app opens afresh: a new shop, with what the last one wrote down.
    func launch() {
        said = []
        shop = Shop(products: list, till: apple, file: file, now: { [apple] in apple.time })!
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
        guard let last = said.last(where: { $0["ask"] as? Int == number }) else { return "silence" }
        return [last["answer"] as? String, last["why"] as? String].compactMap { $0 }.joined(separator: " ")
    }
    func item(_ id: String) -> [String: Any] { (said.last?["items"] as? [[String: Any]])?.first { $0["id"] as? String == id } ?? [:] }
    func has(_ id: String) -> Bool { item(id)["owned"] as? Bool == true }
    var news: [String] { said.filter { $0["did"] as? String == "news" }.map { "\($0["answer"]!) \($0["id"]!)" } }
    private struct Kept: Decodable { let owned: [String], monthly: Monthly? }
    private var kept: Kept? { try? JSONDecoder().decode(Kept.self, from: Data(contentsOf: file)) }
    var written: [String] { kept?.owned ?? [] }
    var on: [String: Any]? { said.last?["monthly"] as? [String: Any] }
    var paid: Int { apple.sheets.filter { $0 != "password" }.count }
}

@main struct Run {
    @MainActor static func main() async {
        await monthlies(); await looking(); await buying(); await notBuying(); await hostile(); await elsewhere(); await refunds(); await remembering(); await restoring()
        try? FileManager.default.removeItem(at: base)
        print(failed == 0 ? "shop: every check passed" : "shop: \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }

    @MainActor static func monthlies() async {
        let day: TimeInterval = 86_400
        let p = Phone("monthly"); await p.ask("look")
        check("nothing is on at first", p.on == nil && p.item("small")["price"] as? String == "$1.11")
        p.apple.honoured = { [unowned p] _ in (try? Data(contentsOf: p.file)) != nil }
        let start = p.apple.time
        check("a monthly tip is started", await p.ask("buy", "small") == "bought" && p.on?["id"] as? String == "small" && p.on?["renews"] as? Bool == true)
        check("since today, and paid up to a month from now", p.on?["since"] as? Double == start.timeIntervalSince1970 * 1000 && p.on?["until"] as? Double == (start + MadeUpApple.month).timeIntervalSince1970 * 1000)
        check("written down before Apple was told it's finished", p.apple.atFinish == [true])
        let same = await p.ask("buy", "small"), other = await p.ask("buy", "big")
        check("a second one is never sold, whatever the amount", same == "refused owned" && other == "refused owned" && p.paid == 1)

        p.apple.time += 30 * day; await p.apple.elsewhere("small"); await p.settle()
        check("the next month's payment: still on, since the first day, and finished", p.on?["since"] as? Double == start.timeIntervalSince1970 * 1000 && p.on?["until"] as? Double == (start + 60 * day).timeIntervalSince1970 * 1000 && p.apple.made.allSatisfy(\.finished))
        await p.apple.again(0); await p.settle(); await p.ask("look")
        check("last month's sale heard again changes nothing", p.on?["until"] as? Double == (start + 60 * day).timeIntervalSince1970 * 1000)

        p.said = []; await p.apple.change(renews: true, next: "big"); await p.settle()
        check("they pick another amount for next month: the page hears", p.news == ["changed small"] && p.on?["next"] as? String == "big", "\(p.news)")
        await p.apple.change(renews: false); await p.settle()
        check("they stop it: on until the day it's paid up to, and it says it won't renew", p.on?["renews"] as? Bool == false && p.on?["next"] == nil)
        p.apple.time += 29 * day; await p.ask("look")
        check("the day before, still on", p.on != nil)
        p.apple.time += 2 * day; await p.ask("look")
        check("the day after, off, and nothing's said about it", p.on == nil && !p.news.contains("gone small") && !p.has("small"))
        check("so it can be started again", await p.ask("buy", "big") == "bought" && p.on?["id"] as? String == "big")
        await p.apple.refund(p.apple.made.count - 1); await p.settle()
        check("a refund ends it at once", p.on == nil && p.news.last == "gone big", "\(p.news)")

        let q = Phone("monthly-dark"); await q.ask("look"); await q.ask("buy", "small")
        q.apple.forgetful = true; q.apple.signal = false; q.apple.time += 20 * day; q.launch(); await q.ask("look")
        check("no signal, and Apple's list comes back empty: still on, from the first word", q.on != nil && q.said.first?["monthly"] != nil)
        q.apple.time += 11 * day; await q.ask("look")
        check("but not past the day it was paid up to", q.on == nil)
        q.apple.forgetful = false; q.apple.signal = true; q.apple.time -= 11 * day; await q.ask("look")
        await q.apple.refund(0); q.apple.forgetful = true; q.launch(); await q.ask("look")
        check("nor after a refund", q.on == nil)

        let r = Phone("monthly-new-phone", apple: p.apple); p.apple.time += day; _ = p.apple.make("small"); p.apple.made[p.apple.made.count - 1].finished = true
        await r.ask("look")
        check("a new phone knows without being asked to restore", r.on?["id"] as? String == "small" && !p.apple.sheets.contains("password"))

        let m = Phone("monthly-manage"); await m.ask("look"); await m.ask("buy", "small")
        m.apple.next = [.hold]
        let managing = Task { await m.ask("manage") }; await m.apple.sheetIsUp()
        let buying = await m.ask("buy", "tip"), again = await m.ask("manage")
        check("one sheet at a time, Apple's own included", buying == "refused busy" && again == "refused busy")
        m.apple.renews = false; m.apple.letGo()
        check("change or stop: Apple's sheet, and what they did there shows when it closes", await managing.value == "managed" && m.on?["renews"] as? Bool == false && m.apple.sheets == ["small", "manage"])
        await m.ask("manage"); await m.ask("manage")
        check("a page that keeps opening it is stopped", await m.ask("manage") == "refused wait" && m.apple.sheets.count == 4)

        let w = Phone("monthly-parent"); await w.ask("look"); w.apple.next = [.wait]
        check("a parent has to say yes: not on yet", await w.ask("buy", "small") == "waiting" && w.on == nil)
        await w.apple.elsewhere("small"); await w.settle()
        check("the parent says yes", w.on != nil && w.news == ["came small"])
        let words = w.said.last?["sheet"] as? [String: String]
        check("the sheet's words come from the app's own file", words?["title"] == "A tip" && words?["privacy"] == "https://site.test/privacy" && words?["terms"] == nil)
    }

    @MainActor static func looking() async {
        let p = Phone("look")
        check("look: answers at once, then with Apple's prices", await p.ask("look") == "prices" && p.said.map { $0["answer"] as! String } == ["here", "prices"])
        check("a price and a name are Apple's, never the file's", p.item("croc")["price"] as? String == "$1.11" && p.item("croc")["name"] as? String == "Apple's name")
        let q = Phone("look-dark"); q.apple.signal = false
        check("no signal: it says so, with no made-up price", await q.ask("look") == "no-prices" && q.item("croc")["price"] == nil && q.item("croc")["name"] as? String == "Croc")
        q.apple.signal = true; await q.ask("look"); q.apple.signal = false
        check("signal lost later: the prices it had stay", await q.ask("look") == "no-prices" && q.item("tip")["price"] as? String == "$1.11")
        let r = Phone("look-off"); r.apple.open = false; await r.ask("look")
        check("purchases turned off on the phone: the page is told", r.said.last?["canBuy"] as? Bool == false)
        check("a products.json that isn't whole opens no shop", Shop(products: Data(String(decoding: list, as: UTF8.self).replacingOccurrences(of: "forever", with: "weekly").utf8), till: p.apple, file: p.file) == nil)
    }

    @MainActor static func buying() async {
        let p = Phone("buy"); await p.ask("look")
        p.apple.honoured = { [unowned p] in $0 == "tip" || p.written.contains($0) }
        check("a forever is bought", await p.ask("buy", "croc") == "bought" && p.has("croc") && !p.has("bull"))
        check("it was written down before Apple was told it's finished", p.apple.atFinish == [true] && p.apple.made.allSatisfy(\.finished))
        check("buying it twice never reaches Apple", await p.ask("buy", "croc") == "refused owned" && p.paid == 1)
        check("a tip is bought", await p.ask("buy", "tip") == "bought")
        check("and again, as often as they like", await p.ask("buy", "tip") == "bought" && p.paid == 3 && p.apple.made.allSatisfy(\.finished))
        check("a tip is never owned", !p.has("tip") && p.written == ["croc"])
        await p.apple.again(1); await p.settle()
        check("Apple repeating a sale isn't news", p.news.isEmpty, "\(p.news)")
        let q = Phone("buy-unseen")
        check("buying before looking fetches the price first", await q.ask("buy", "croc") == "bought")
        // The folder can't be written, as on a full phone.
        let r = Phone("full")
        try! FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        try! Data().write(to: base.appendingPathComponent("full"))
        check("a phone too full to write it down: theirs now, and not finished, so Apple hands it back", await r.ask("buy", "croc") == "bought" && r.has("croc") && !r.apple.made[0].finished)
    }

    @MainActor static func notBuying() async {
        let p = Phone("not"); await p.ask("look")
        p.apple.next = [.close]
        check("they close Apple's sheet", await p.ask("buy", "croc") == "closed" && !p.has("croc"))
        p.apple.next = [.wait]
        check("a parent has to say yes: waiting, and nothing unlocked", await p.ask("buy", "croc") == "waiting" && !p.has("croc") && p.apple.made.isEmpty)
        await p.apple.elsewhere("croc"); await p.settle()
        check("the parent says yes: it's theirs, and the page hears", p.has("croc") && p.news == ["came croc"] && p.apple.made[0].finished, "\(p.news)")
        p.apple.time += 61; p.apple.next = [.unsure]
        check("Apple's signature doesn't check out: nothing unlocked", await p.ask("buy", "bull") == "failed unsure" && !p.has("bull"))
        p.apple.next = [.throwing(.signal)]
        check("the signal goes in the middle", await p.ask("buy", "bull") == "failed signal" && !p.has("bull"))
        p.apple.time += 61; p.apple.next = [.throwing(.off)]
        check("Apple won't let this person buy", await p.ask("buy", "bull") == "refused off")
        p.apple.next = [.throwing(.other)]
        check("Apple breaks", await p.ask("buy", "bull") == "failed apple")
        p.apple.open = false; p.apple.time += 61
        let before = p.paid
        check("purchases turned off: Apple isn't asked", await p.ask("buy", "bull") == "refused off" && p.paid == before)
        let q = Phone("not-dark"); q.apple.signal = false
        check("no signal from the start: Apple isn't asked", await q.ask("buy", "croc") == "failed signal" && q.paid == 0)
        // The sale lands by the other door while the sheet is still up, and then the sheet says it failed.
        let r = Phone("not-crossed"); await r.ask("look")
        r.apple.next = [.hold]
        let asking = Task { await r.ask("buy", "tip") }; await r.apple.sheetIsUp()
        await r.apple.elsewhere("tip"); r.apple.letGo()
        let said = await asking.value
        check("a sale that lands while its sheet says no is still a yes, said once", said == "bought" && r.news.isEmpty && r.apple.made[0].finished, said)
    }

    @MainActor static func hostile() async {
        let p = Phone("hostile"); await p.ask("look")
        check("something that isn't for sale here", await p.ask("buy", "com.someone.else") == "refused unknown" && p.paid == 0)
        check("no id at all", await p.ask("buy") == "refused unknown" && p.paid == 0)
        for wrong: [String: Any] in [["do": 7], [:], ["do": ["buy"]], ["do": "buy", "id": ["croc"]], ["do": "buy", "id": 7, "ask": "x"]] { await p.shop.hear(wrong) }
        check("messages that make no sense do nothing", p.paid == 0)
        for door in ["finish", "own", "grant", "refund", "honoured"] { check("there's no such request as \(door)", await p.ask(door, "croc") == "refused unknown") }
        check("and nothing came of asking", !p.has("croc") && p.written.isEmpty && p.apple.made.isEmpty)
        await p.shop.hear(["do": "buy", "id": "tip", "quantity": 50, "price": "0.01", "owned": true])
        check("extra words don't change what's bought", p.apple.made.count == 1 && p.paid == 1)

        p.apple.next = [.hold]
        let first = Task { await p.ask("buy", "croc") }; await p.apple.sheetIsUp()
        let second = await p.ask("buy", "tip"), third = await p.ask("restore")
        check("one of Apple's sheets at a time", second == "refused busy" && third == "refused busy" && p.apple.sheets == ["tip", "croc"], "\(p.apple.sheets)")
        p.apple.letGo(); _ = await first.value

        let q = Phone("nag"); await q.ask("look")
        q.apple.next = Array(repeating: .close, count: 20)
        var answers: [String] = []
        for _ in 0..<10 { answers.append(await q.ask("buy", "tip")) }
        check("a page that keeps opening the sheet is stopped after three", q.paid == 3 && answers.last == "refused wait", "\(q.paid)")
        check("restore is stopped with it", await q.ask("restore") == "refused wait" && !q.apple.sheets.contains("password"))
        q.apple.time += 61
        check("a minute later it works again", await q.ask("buy", "tip") == "closed")
        q.apple.time -= 86_400
        check("so does a phone whose clock was put back", await q.ask("buy", "tip") == "closed")

        // products.json says a creature is kept; at Apple it was set up as something that's used up.
        let r = Phone("wrong-type", apple: MadeUpApple(["croc": ("$1.11", .tip), "tip": ("$1.11", .forever), "small": ("$1.11", nil)])); await r.ask("look")
        check("set up as the wrong type at Apple: no price, and not sold", r.item("croc")["price"] == nil && r.item("tip")["price"] == nil)
        let croc = await r.ask("buy", "croc"), tip = await r.ask("buy", "tip")
        check("even when a page asks anyway", croc == "refused not-on-sale" && tip == "refused not-on-sale" && r.paid == 0, "\(croc), \(tip)")
        check("nor a monthly tip that Apple would charge every week", await r.ask("buy", "small") == "refused not-on-sale" && r.item("small")["price"] == nil && r.paid == 0)
    }

    @MainActor static func elsewhere() async {
        let before = Phone.usual(); _ = before.make("tip"); _ = before.make("croc")
        let p = Phone("launch", apple: before); await p.settle()
        check("the app died before finishing: it's done at the next launch", p.apple.made.allSatisfy(\.finished) && p.written == ["croc"])
        check("nobody is told before a page is there", p.said.isEmpty)
        await p.ask("look")
        check("and the page hears of the tip once it is", p.news.contains("came tip"), "\(p.news)")
        await p.ask("look")
        check("once", p.news.filter { $0 == "came tip" }.count == 1)
        let at = await p.apple.elsewhere("from.a.newer.version"); await p.settle()
        check("something only a newer version sells is left with Apple", !p.apple.made[at].finished && !p.written.contains("from.a.newer.version"))
    }

    @MainActor static func refunds() async {
        let p = Phone("refund"); await p.ask("look"); await p.ask("buy", "croc"); await p.ask("buy", "tip")
        await p.apple.refund(0); await p.settle()
        check("a refund takes it back, and the page hears", !p.has("croc") && p.written.isEmpty && p.news == ["gone croc"], "\(p.news)")
        check("they can buy it again", await p.ask("buy", "croc") == "bought" && p.has("croc"))
        await p.apple.refund(1); await p.settle()
        check("a refunded tip changes nothing", p.news == ["gone croc"] && p.has("croc"))
        // Bought by one person and shared by another in the family: losing one leaves the other.
        let both = await p.apple.elsewhere("croc"); await p.apple.refund(both); await p.settle()
        check("a family stops sharing something they also bought: still theirs", p.has("croc") && p.written == ["croc"] && p.news == ["gone croc"], "\(p.news)")
        let r = Phone("refund-early"); await r.ask("look"); await r.ask("buy", "croc"); r.apple.behind = true
        await r.apple.refund(0); await r.settle()
        check("a refund counts from the moment it's heard, before Apple's list catches up", !r.has("croc") && r.written.isEmpty && r.news == ["gone croc"])
        let q = Phone("refund-away"); await q.ask("look"); await q.ask("buy", "bull")
        q.apple.made[0].back = true; q.launch(); await q.ask("look")
        check("refunded while the app was closed: gone at the next look", !q.has("bull") && q.written.isEmpty)
    }

    @MainActor static func remembering() async {
        let p = Phone("remember"); await p.ask("look"); await p.ask("buy", "croc")
        p.apple.forgetful = true; p.apple.signal = false; p.launch(); await p.ask("look")
        check("no signal, and Apple's list comes back empty: still theirs", p.has("croc") && p.said.first.map { ($0["items"] as! [[String: Any]])[3]["owned"] as! Bool } == true)
        let q = Phone("new-phone", apple: p.apple); p.apple.forgetful = false; p.apple.signal = true; await q.ask("look")
        check("a new phone has it without being asked to restore", q.has("croc") && q.written == ["croc"] && !p.apple.sheets.contains("password"))
        try! Data("not json".utf8).write(to: p.file); p.launch(); await p.ask("look")
        check("what the phone wrote down is spoiled: Apple's list puts it right", p.has("croc"))
    }

    @MainActor static func restoring() async {
        let p = Phone("restore"); _ = p.apple.make("croc"); p.apple.made[0].finished = true; p.apple.forgetful = true
        await p.ask("look")
        check("not showing", !p.has("croc"))
        check("restore brings it back", await p.ask("restore") == "restored" && p.has("croc"))
        p.apple.next = [.throwing(.closed)]
        check("they close the password box", await p.ask("restore") == "closed")
        p.apple.time += 61; p.apple.next = [.throwing(.signal)]
        check("no signal", await p.ask("restore") == "failed signal")
        let at = p.apple.make("tip"); p.apple.time += 61
        check("restore finishes a sale that got stuck", await p.ask("restore") == "restored" && p.apple.made[at].finished && p.news == ["came tip"], "\(p.news)")
    }
}
