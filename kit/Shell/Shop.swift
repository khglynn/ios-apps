import Foundation

/// What an app sells, and the rules it's sold by. A page draws it and asks (tips.js); this decides. What each side says is in SHOP.md.
///
///   - Only what's in the app's own products.json is for sale, so a page can't sell something Apple never reviewed.
///   - One of Apple's sheets at a time, and a page that keeps opening them for nothing has to wait.
///   - Nothing a page says unlocks, finishes or refunds anything.
///   - A sale is finished with Apple only after it's been honoured. Until then Apple hands it back every time the app opens.
///   - What someone owns is Apple's word, and this phone remembers it, because Apple's list can come back short. Only Apple saying
///     a sale was taken back (a refund, or a family that stopped sharing) takes a thing away.
///
/// Foundation only, so kit/test/shop can run it on any Mac with a made-up Apple. AppleTill.swift is the real one.
@MainActor final class Shop {
    /// A line of products.json. `monthly` renews until they stop it, one at a time. A `tip` can be given again and again. Neither
    /// unlocks anything. A `forever` is bought once and kept. No app sells the last two yet.
    struct Item: Decodable {
        enum Kind: String, Decodable { case monthly, tip, forever }
        let id: String, kind: Kind, name: String
    }
    /// The sheet's words, from the same file, so what someone reads beside a price is what Apple reviewed.
    struct Words: Codable { let button: String, title: String, words: String, line: String, privacy: String, terms: String? }
    private struct Products: Decodable { let sheet: Words, products: [Item] }
    /// What this phone writes down.
    private struct Kept: Codable, Equatable { var owned: Set<String> = [], monthly: Monthly? }
    /// What was asked for came to this, and why when it came to nothing.
    private typealias Answer = (said: String, why: String?)

    /// Where everything said to the page goes (ShopDoor.swift).
    var say: ([String: Any]) -> Void = { _ in }

    private let items: [Item], words: Words, till: Till, file: URL, now: () -> Date
    private var tags: [String: Tag] = [:]
    private var kept: Kept
    /// The monthly tip that's on right now. One Apple hasn't said more about is over on the day it was paid up to.
    private var monthly: Monthly? { kept.monthly.flatMap { $0.until > now() ? $0 : nil } }
    /// What one of Apple's sheets is up for, and whether that very thing came in by the other door meanwhile.
    private var sheet: String?, came = false
    /// When Apple's last few sheets came to nothing.
    private var wasted: [Date] = []
    /// Tips already said thanks for, by Apple's number.
    private var thanked: Set<String> = []
    /// News from before a page was there to hear it. Nil once one has looked.
    private var unsaid: [(String, String)]? = []

    /// Nil when products.json can't be read whole: better no shop than half of one.
    init?(products: Data, till: Till, file: URL, now: @escaping () -> Date = { .now }) {
        guard let read = try? JSONDecoder().decode(Products.self, from: products), !read.products.isEmpty else { return nil }
        items = read.products
        words = read.sheet
        self.till = till
        self.file = file
        self.now = now
        kept = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Kept.self, from: $0) } ?? Kept()
    }

    /// As the app launches, before any page: Apple hands over unfinished sales once, to whoever is listening right then.
    func start() {
        Task { await till.listen { await self.arrived($0) } }
        Task { await till.watch { await self.changed() } }
        Task { await count() }
    }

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
        guard let kind = kind(id) else { return ("refused", "unknown") }
        guard till.open else { return ("refused", "off") }
        guard sheet == nil else { return ("refused", "busy") }
        guard !tooMany else { return ("refused", "wait") }
        // Another amount is a change to the one they have, and Apple's own sheet does that (manage).
        guard kind == .monthly ? monthly == nil : !kept.owned.contains(id) else { return ("refused", "owned") }
        sheet = id
        came = false
        defer { sheet = nil }
        if tags[id] == nil { guard await price() else { return ("failed", "signal") } }
        guard tags[id] != nil else { return ("refused", "not-on-sale") }

        var answer: Answer
        do {
            switch try await till.sell(id) {
            case .yes(let sale):
                thanked.insert(sale.number)
                await honour(sale)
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

    /// For when something bought isn't showing. iOS may ask for a password, so these count as sheets too.
    private func restore() async -> Answer {
        guard sheet == nil else { return ("refused", "busy") }
        guard !tooMany else { return ("refused", "wait") }
        sheet = "restore"
        defer { sheet = nil }
        wasted.append(now())
        do { try await till.sync() } catch { return why(error) }
        for sale in await till.unfinished() { await arrived(sale) }
        await count()
        return ("restored", nil)
    }

    /// Apple's own sheet for changing the amount or stopping.
    private func manage() async -> Answer {
        guard sheet == nil else { return ("refused", "busy") }
        guard !tooMany else { return ("refused", "wait") }
        sheet = "manage"
        defer { sheet = nil }
        wasted.append(now())
        do { try await till.manage() } catch { return why(error) }
        await count()
        return ("managed", nil)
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

    private func kind(_ id: String) -> Item.Kind? { items.first { $0.id == id }?.kind }

    /// A sale that came from somewhere else: a parent's yes, a bank's, another phone, the next month's. Or one taken back.
    private func arrived(_ sale: Sale) async {
        let mine = sale.item == sheet && !sale.takenBack, before = kept, had = monthly
        guard let kind = await honour(sale) else { return }
        if mine { came = true; thanked.insert(sale.number); return }       // buy() is about to say so
        switch kind {
        case .monthly: if monthly != had { news(had == nil ? "came" : monthly == nil ? "gone" : "changed", sale.item) }
        case .tip: if !sale.takenBack, thanked.insert(sale.number).inserted { news("came", sale.item) }
        case .forever: if kept != before { news(sale.takenBack ? "gone" : "came", sale.item) }
        }
    }

    /// Apple says a monthly tip was stopped, started again, or moved to another amount.
    private func changed() async {
        let had = monthly
        await count()
        if monthly != had, let id = (monthly ?? had)?.item { news("changed", id) }
    }

    /// Honours a sale, and only then tells Apple it's finished. One this version of the app doesn't sell is left with Apple, for a
    /// version that does.
    @discardableResult private func honour(_ sale: Sale) async -> Item.Kind? {
        guard let kind = kind(sale.item) else { return nil }
        switch kind {
        case .tip: break
        case .forever: if sale.takenBack { kept.owned.remove(sale.item) } else { kept.owned.insert(sale.item) }
        case .monthly:
            if sale.takenBack { kept.monthly = nil }
            // A month that's already over has nothing left to honour.
            else if let until = sale.until, until > now() { kept.monthly = Monthly(item: sale.item, since: sale.since, until: until, renews: true) }
        }
        guard kind == .tip || save() else { return kind }
        if sale.takenBack { await count() }      // it may still be theirs: bought by one and shared by another, or an earlier month
        await sale.finish()
        return kind
    }

    /// What this person owns: Apple's list, and what this phone remembers that Apple hasn't said was taken back.
    private func count() async {
        let before = kept
        let listed = Set(await till.owned().filter { !$0.takenBack }.map(\.item))
        var gone: Set<String> = []
        for id in kept.owned.subtracting(listed) where await till.latest(id)?.takenBack == true { gone.insert(id) }
        kept.owned = kept.owned.union(listed).subtracting(gone)

        if let on = await till.monthly(), kind(on.item) == .monthly, on.until > now() { kept.monthly = on }
        else if let mine = kept.monthly { if await till.latest(mine.item)?.takenBack == true || mine.until <= now() { kept.monthly = nil } }
        if kept != before { save() }
    }

    @discardableResult private func save() -> Bool {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(kept).write(to: file, options: .atomic)
            return true
        } catch { return false }
    }

    private func price() async -> Bool {
        guard let found = try? await till.tags(for: items.map(\.id)), !found.isEmpty else { return false }
        // Something set up at Apple as another type isn't sold: a monthly tip that Apple charges every week, say.
        tags = found.filter { $0.value.kind == kind($0.key) }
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
            var one: [String: Any] = ["id": item.id, "kind": item.kind.rawValue, "name": tags[item.id]?.name ?? item.name,
                                      "owned": kept.owned.contains(item.id) || monthly?.item == item.id]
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
    /// The lasting things this person owns, by Apple's list.
    func owned() async -> [Sale]
    /// The newest sale of one thing, even one taken back.
    func latest(_ id: String) async -> Sale?
    /// The monthly tip that's on, by Apple's list.
    func monthly() async -> Monthly?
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
/// `kind`: by Apple's own record of what type it is. Nil for a type this app has no word for.
struct Tag { let name: String, price: String, kind: Shop.Item.Kind? }
/// A sale Apple has signed for. `number` is Apple's. `since` is the first of its line, `until` the day a month is paid up to.
struct Sale { let number: String, item: String, takenBack: Bool, since: Date, until: Date?, finish: @MainActor () async -> Void }
/// A monthly tip that's on. `renews` is false once they've stopped it, and nil when Apple hasn't said. `next`: another amount from then on.
struct Monthly: Codable, Equatable { let item: String, since: Date, until: Date; var renews: Bool? = nil, next: String? = nil }
/// `unsure`: Apple said yes, but its signature didn't check out here. `waiting`: a parent or a bank has to say yes first.
enum Sold { case yes(Sale), unsure, waiting, closed }
enum TillTrouble: Error { case signal, closed, off, other }
