import Foundation

/* Apple, made up, for kit/test/shop and kit/test/tips. It keeps what it sold, as Apple does, and does what a test tells it to. */

@MainActor final class MadeUpApple: Till {
    struct Made { let number: String, item: String, since: Date; var until: Date?, back = false, finished = false }
    /// What to do the next time its sheet goes up.
    enum Next { case pay, close, wait, unsure, throwing(TillTrouble), hold }
    /// The price, and whether Apple has it down as renewing every month.
    typealias Shelf = [String: (price: String, monthly: Bool)]
    static let month: TimeInterval = 30 * 86_400

    var time = Date(timeIntervalSince1970: 1_798_000_000), open = true, signal = true
    var shelf: Shelf
    var next: [Next] = [], made: [Made] = []
    /// Whether the monthly tip goes on after this month, and at which amount.
    var renews = true, nextAmount: String?
    /// Apple's list of what's on comes back empty, as it sometimes does.
    var forgetful = false
    /// Its one telling, at launch, of what's unfinished went by with nobody listening.
    var deaf = false
    /// Its answer about one thing hasn't caught up with the refund it just told us of.
    var behind = false
    /// Every sheet it put up, and every password it asked for, in order.
    var sheets: [String] = []
    /// It never answers when it's told a sale is finished.
    var stuck = false
    /// What Shop had done by the time each sale was finished.
    var atFinish: [Bool] = [], honoured: (String) -> Bool = { _ in true }
    private var hears: ((Sale) async -> Void)?, watches: (() async -> Void)?, held: [CheckedContinuation<Void, Never>] = []

    init(_ shelf: Shelf) { self.shelf = shelf }

    func tags(for ids: [String]) async throws -> [String: Tag] {
        guard signal else { throw TillTrouble.signal }
        return shelf.filter { ids.contains($0.key) }.mapValues { Tag(name: "Apple's name", price: $0.price, monthly: $0.monthly) }
    }
    func sell(_ id: String) async throws -> Sold {
        sheets.append(id)
        switch next.isEmpty ? .pay : next.removeFirst() {
        case .pay: return .yes(sale(make(id)))
        case .close: return .closed
        case .wait: return .waiting
        case .unsure: return .unsure
        case .throwing(let trouble): throw trouble
        case .hold: await withCheckedContinuation { held.append($0) }; return .closed
        }
    }
    /// Apple takes its time over what's on, and the answer is from when it was asked.
    var slow = false
    func monthly() async -> Monthly? {
        let answer = list
        if slow { slow = false; await withCheckedContinuation { held.append($0) } }
        return answer
    }
    private var list: Monthly? {
        guard !forgetful, let one = made.last(where: { !$0.back && ($0.until ?? .distantPast) > time }) else { return nil }
        return Monthly(item: one.item, since: one.since, until: one.until!, renews: renews, next: nextAmount)
    }
    func latest(_ id: String) async -> Sale? {
        guard !behind, let at = made.indices.last(where: { made[$0].item == id }), !forgetful || made[at].back else { return nil }
        return sale(at)
    }
    func unfinished() async -> [Sale] { made.indices.filter { !made[$0].finished }.map(sale) }
    func sync() async throws {
        sheets.append("password")
        if case .throwing(let trouble)? = next.first { next.removeFirst(); throw trouble }
        forgetful = false
    }
    func manage() async throws {
        sheets.append("manage")
        if case .hold? = next.first { next.removeFirst(); await withCheckedContinuation { held.append($0) } }
    }
    func listen(_ heard: @escaping @MainActor (Sale) async -> Void) async {
        hears = heard
        guard !deaf else { return }
        for at in made.indices where !made[at].finished { await heard(sale(at)) }      // as Apple does, once, at launch
    }
    func watch(_ changed: @escaping @MainActor () async -> Void) async { watches = changed }

    /// A sheet left up (`hold`), or an answer that's taking its time (`slow`): wait for it, and then let the first one go.
    func sheetIsUp(_ many: Int = 1) async { while held.count < many { await Task.yield() } }
    func letGo() { held.removeFirst().resume() }
    /// A sale made somewhere else.
    @discardableResult func elsewhere(_ id: String) async -> Int { let at = make(id); await hears?(sale(at)); return at }
    func again(_ at: Int) async { await hears?(sale(at)) }
    func refund(_ at: Int) async { made[at].back = true; await hears?(sale(at)) }
    /// They stop it, or change the amount, in Apple's own sheet or in Settings.
    func change(renews: Bool, next amount: String? = nil) async { self.renews = renews; nextAmount = amount; await watches?() }
    func make(_ id: String) -> Int {
        made.append(Made(number: "\(made.count + 1)", item: id, since: made.first?.since ?? time, until: time + Self.month))
        return made.count - 1
    }
    private func sale(_ at: Int) -> Sale {
        let one = made[at]
        return Sale(number: one.number, item: one.item, takenBack: one.back, since: one.since, until: one.until) { if self.stuck { return await withCheckedContinuation { self.held.append($0) } }; self.made[at].finished = true; self.atFinish.append(self.honoured(one.item)) }
    }
}
