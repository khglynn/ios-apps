import Foundation

/// The monthly tip, and the rules it's sold by. A page draws it and asks (tips.js); this decides. What each side says is in SHOP.md.
///
///   - Only what's in the app's own products.json is for sale, so a page can't sell something Apple never reviewed.
///   - One monthly tip at a time, and one of Apple's sheets at a time. A page that keeps opening them for nothing has to wait.
///   - Nothing a page says finishes or refunds anything, or says a tip was paid.
///   - A sale is finished with Apple only after it's been written down. Until then Apple hands it back every time the app opens.
///   - Whether a tip is on is Apple's word, and this phone remembers it, because Apple's list can come back empty by mistake. Only a
///     refund, or the day it was paid up to, ends one.
///
/// Foundation only, so kit/test/shop can run it on any Mac with a made-up Apple. AppleTill.swift is the real one.
@MainActor final class Shop {
    /// A line of products.json.
    struct Item: Decodable {
        enum Kind: String, Decodable { case monthly }
        let id: String, kind: Kind, name: String
    }
    /// The sheet's words, from the same file, so what someone reads beside a price is what Apple reviewed.
    struct Words: Decodable { let button: String, title: String, words: String, line: String, privacy: String, terms: String? }
    private struct Products: Decodable { let sheet: Words, products: [Item] }
    /// What this phone writes down.
    private struct Written: Codable { var monthly: Monthly? }
    /// What was asked for came to this, and why when it came to nothing.
    private typealias Answer = (said: String, why: String?)

    /// Where everything said to the page goes (ShopDoor.swift).
    var say: ([String: Any]) -> Void = { _ in }

    private let items: [Item], words: Words, till: Till, file: URL, now: () -> Date
    private var tags: [String: Tag] = [:]
    /// The last monthly tip this phone knows of, and how many times that has changed.
    private var kept: Monthly? { didSet { changes += 1 } }
    private var changes = 0
    /// The one that's on right now.
    private var monthly: Monthly? { kept.flatMap { $0.until > now() ? $0 : nil } }
    /// What one of Apple's sheets is up for, and whether that very thing came in by the other door meanwhile.
    private var sheet: String?, came = false
    /// When Apple's last few sheets came to nothing.
    private var wasted: [Date] = []
    /// News from before a page was there to hear it. Nil once one has looked.
    private var unsaid: [(String, String)]? = []
    private var ears: [Task<Void, Never>] = []

    /// Nil when products.json can't be read whole: better no shop than half of one.
    init?(products: Data, till: Till, file: URL, now: @escaping () -> Date = { .now }) {
        guard let read = try? JSONDecoder().decode(Products.self, from: products), !read.products.isEmpty else { return nil }
        items = read.products
        words = read.sheet
        self.till = till
        self.file = file
        self.now = now
        kept = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Written.self, from: $0) }?.monthly
    }

    /// As the app launches, before any page: Apple hands over unfinished sales once, to whoever is listening right then. It's asked
    /// for them as well, in case that moment was missed.
    func start() {
        ears = [Task { await till.listen { await self.arrived($0) } },
                Task { await till.watch { await self.changed() } },
                Task { for sale in await till.unfinished() { await arrived(sale) }; await count() }]
    }
    /// For tests. An app's shop is open as long as the app is.
    func stop() { ears.forEach { $0.cancel() } }

    // MARK: What a page can ask

    func hear(_ asked: [String: Any]) async {
        guard let what = asked["do"] as? String else { return }
        let ask = asked["ask"] as? Int, id = asked["id"] as? String
        switch what {
        case "look": await look(ask)
        case "buy": tell("buy", await buy(id ?? ""), id, ask)
        case "restore": tell("restore", await restore(), nil, ask)
        case "manage": tell("manage", await manage(), nil, ask)
        default: tell(what, ("refused", "unknown"), id, ask)       // a page newer than this app
        }
    }

    /// Answers twice: at once from what this phone remembers, then with Apple's prices, or without them.
    private func look(_ ask: Int?) async {
        tell("look", ("here", nil), nil, ask)
        let news = unsaid ?? []
        unsaid = nil
        news.forEach { tell("news", ($0.0, nil), $0.1, nil) }
        await count()
        let reached = await price()
        tell("look", (reached ? "prices" : "no-prices", nil), nil, ask)
    }

    private func buy(_ id: String) async -> Answer {
        guard sells(id) else { return ("refused", "unknown") }
        guard till.open else { return ("refused", "off") }
        guard sheet == nil else { return ("refused", "busy") }
        guard !tooMany else { return ("refused", "wait") }
        // Another amount is a change to the one they have, and Apple's own sheet does that (manage).
        guard monthly == nil else { return ("refused", "owned") }
        sheet = id
        came = false
        defer { sheet = nil }
        if tags[id] == nil { guard await price() else { return ("failed", "signal") } }
        guard tags[id] != nil else { return ("refused", "not-on-sale") }

        var answer: Answer
        do {
            switch try await till.sell(id) {
            case .yes(let sale):
                _ = await honour(sale)
                Task { await changed() }
                answer = ("bought", nil)
            case .unsure: answer = ("failed", "unsure")
            case .waiting: answer = ("waiting", nil)
            case .closed: answer = ("closed", nil)
            }
        } catch {
            answer = why(error)
        }
        if came { answer = ("bought", nil) }
        if answer.said == "bought" { wasted = [] } else { wasted.append(now()) }
        return answer
    }

    /// For when a tip isn't showing. iOS may ask for a password, so these count as sheets too.
    private func restore() async -> Answer {
        await withSheet("restore") {
            try await till.sync()
            for sale in await till.unfinished() { await arrived(sale) }
            await count()
            return "restored"
        }
    }

    /// Apple's own sheet for changing the amount or stopping.
    private func manage() async -> Answer {
        await withSheet("manage") {
            try await till.manage()
            await count()
            return "managed"
        }
    }

    private func withSheet(_ what: String, _ work: () async throws -> String) async -> Answer {
        guard sheet == nil else { return ("refused", "busy") }
        guard !tooMany else { return ("refused", "wait") }
        sheet = what
        defer { sheet = nil }
        wasted.append(now())
        do { return (try await work(), nil) } catch { return why(error) }
    }

    private func why(_ error: Error) -> Answer {
        switch error as? TillTrouble {
        case .closed: ("closed", nil)
        case .off: ("refused", "off")
        case .signal: ("failed", "signal")
        case .other, nil: ("failed", "apple")
        }
    }

    /// Three sheets in a minute with nothing bought is a page gone wrong, or one up to something.
    private var tooMany: Bool { wasted.filter { (0..<60).contains(now().timeIntervalSince($0)) }.count >= 3 }

    // MARK: Sales

    private func sells(_ id: String) -> Bool { items.contains { $0.id == id } }

    /// A sale that came from somewhere else: a parent's yes, a bank's, another phone, the next month's. Or one taken back.
    private func arrived(_ sale: Sale) async {
        // One only a newer version of the app sells is left with Apple, unfinished, for that version.
        guard sells(sale.item) else { return }
        let had = monthly, new = await honour(sale)
        if sale.takenBack {
            await count()                                  // Apple's list has the last word
            if had != nil, monthly == nil { news("gone", sale.item) }
        } else if new {
            Task { await changed() }
            if had != nil { news("changed", sale.item) } else if sale.item == sheet { came = true } else { news("came", sale.item) }
        }
    }

    /// Writes a sale down, and only then tells Apple it's finished. True when it changed what's on. A month that's over, or one this
    /// phone already knows about, changes nothing. Whether it renews isn't in a sale: `changed` asks.
    private func honour(_ sale: Sale) async -> Bool {
        let had = monthly
        if sale.takenBack {
            changes += 1                                   // whatever Apple said before this is out of date
            // The month that's on, or a later one. An earlier month's refund, or one they moved up from, leaves this one alone.
            if let kept, let until = sale.until, until >= kept.until { self.kept = nil }
        }
        else if let until = sale.until, until > monthly?.until ?? now() { kept = Monthly(item: sale.item, since: sale.since, until: until) }
        let new = monthly != had
        guard save() else { return new }
        Task { await sale.finish() }                       // Apple can take its time to hear it, and they shouldn't wait to be thanked
        return new
    }

    /// Apple may know more than it did: they stopped it, started it again, or moved to another amount.
    private func changed() async {
        let had = monthly
        await count()
        if monthly != had, let id = (monthly ?? had)?.item { news("changed", id) }
    }

    /// Whether one is on: by Apple's list, or by what this phone remembers and Apple hasn't said is over.
    private func count() async {
        let before = changes
        let listed = await till.monthly().flatMap { sells($0.item) ? $0 : nil }
        var over = false
        if listed == nil, let kept { over = await till.latest(kept.item)?.takenBack == true || kept.until <= now() }
        // Something changed while Apple was answering, so this answer may be the older one.
        guard changes == before else { return await count() }
        if let listed { if kept != listed { kept = listed; save() } } else if over { kept = nil; save() }
    }

    @discardableResult private func save() -> Bool {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(Written(monthly: kept)).write(to: file, options: .atomic)
            return true
        } catch { return false }
    }

    private func price() async -> Bool {
        guard let found = try? await till.tags(for: items.map(\.id)), !found.isEmpty else { return false }
        // Something set up at Apple another way isn't sold: a monthly tip that Apple charges every week, say.
        tags = found.filter { $0.value.monthly }
        return true
    }

    // MARK: What the page is told

    private func news(_ said: String, _ id: String) {
        if unsaid == nil { tell("news", (said, nil), id, nil) } else { unsaid?.append((said, id)) }
    }

    /// Everything said carries the whole shelf, so a page that missed something is right again at the next word.
    private func tell(_ did: String, _ answer: Answer, _ id: String?, _ ask: Int?) {
        var all: [String: Any] = ["did": did, "answer": answer.said, "canBuy": till.open]
        all["why"] = answer.why
        all["id"] = id
        all["ask"] = ask
        all["sheet"] = ["button": words.button, "title": words.title, "words": words.words, "line": words.line, "privacy": words.privacy, "terms": words.terms].compactMapValues { $0 }
        if let on = monthly {
            var one: [String: Any] = ["id": on.item, "since": on.since.timeIntervalSince1970 * 1000, "until": on.until.timeIntervalSince1970 * 1000]
            one["renews"] = on.renews
            one["next"] = on.next
            all["monthly"] = one
        }
        all["items"] = items.map { item in
            var one: [String: Any] = ["id": item.id, "kind": item.kind.rawValue, "name": tags[item.id]?.name ?? item.name, "owned": monthly?.item == item.id]
            one["price"] = tags[item.id]?.price
            return one
        }
        say(all)
    }
}

/// Who takes the money: Apple (AppleTill.swift), or a made-up one in the tests. Another company's would go here, and neither the
/// rules above nor any page would change.
@MainActor protocol Till {
    /// Screen Time or a work phone can turn purchases off.
    var open: Bool { get }
    /// What's on sale now, by id. Throws when Apple can't be reached.
    func tags(for ids: [String]) async throws -> [String: Tag]
    /// Puts Apple's sheet up and waits for the person. Throws a TillTrouble.
    func sell(_ id: String) async throws -> Sold
    /// The monthly tip that's on, by Apple's list.
    func monthly() async -> Monthly?
    /// The newest sale of one thing, even one taken back.
    func latest(_ id: String) async -> Sale?
    func unfinished() async -> [Sale]
    /// Fetches everything from Apple again. iOS may ask for a password.
    func sync() async throws
    /// Puts up Apple's sheet for changing or stopping what renews.
    func manage() async throws
    /// Hears of every sale made or changed somewhere else, for as long as the app runs.
    func listen(_ heard: @escaping @MainActor (Sale) async -> Void) async
    /// Hears that a monthly tip was stopped, started again or changed, for as long as the app runs.
    func watch(_ changed: @escaping @MainActor () async -> Void) async
}
/// `monthly`: by Apple's own record, it renews every month.
struct Tag { let name: String, price: String, monthly: Bool }
/// A sale Apple has signed for. `number` is Apple's. `since` is the first of its line. `until` is the day it's paid up to, and nil for
/// a month they moved up from, which ended there and then.
struct Sale { let number: String, item: String, takenBack: Bool, since: Date, until: Date?, finish: @MainActor () async -> Void }
/// A monthly tip. `renews` is false once they've stopped it, and nil when Apple hasn't said. `next`: another amount from then on.
struct Monthly: Codable, Equatable { let item: String, since: Date, until: Date; var renews: Bool? = nil, next: String? = nil }
/// `unsure`: Apple said yes, but its signature didn't check out here. `waiting`: a parent or a bank has to say yes first.
enum Sold { case yes(Sale), unsure, waiting, closed }
enum TillTrouble: Error { case signal, closed, off, other }
