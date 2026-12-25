import Foundation

/* Apple, made up, for kit/test/shop and kit/test/shop-page. It keeps what it sold, as Apple does, and does what a test tells it to. */

@MainActor final class MadeUpApple: Till {
    struct Sold1 { let number: String, item: String; var back = false, finished = false }
    /// What to do the next time its sheet goes up.
    enum Next { case pay, close, wait, unsure, throwing(TillTrouble), hold }

    var open = true, signal = true
    /// Set up at Apple: the price, and whether it's the type that's kept.
    var shelf: [String: (price: String, lasts: Bool)]
    var next: [Next] = []
    var sold: [Sold1] = []
    /// Apple's list of what's owned comes back empty, as it sometimes does.
    var forgetful = false
    /// Its answer about one thing hasn't caught up with the refund it just told us of.
    var behind = false
    /// Every sheet it put up, and every password it asked for, in order.
    var sheets: [String] = []
    /// What Shop had done by the time each sale was finished.
    var atFinish: [(String, Bool)] = [], honoured: (String) -> Bool = { _ in true }
    private var hears: ((Sale) async -> Void)?, held: CheckedContinuation<Void, Never>?, count = 0

    init(_ shelf: [String: (price: String, lasts: Bool)]) { self.shelf = shelf }

    func tags(for ids: [String]) async throws -> [String: Tag] {
        guard signal else { throw TillTrouble.signal }
        return shelf.filter { ids.contains($0.key) }.mapValues { Tag(name: "Apple's name", price: $0.price, lasts: $0.lasts) }
    }
    func sell(_ id: String) async throws -> Sold {
        sheets.append(id)
        switch next.isEmpty ? .pay : next.removeFirst() {
        case .pay: return .yes(sale(make(id)))
        case .close: return .closed
        case .wait: return .waiting
        case .unsure: return .unsure
        case .throwing(let trouble): throw trouble
        case .hold: await withCheckedContinuation { held = $0 }; return .closed
        }
    }
    func owned() async -> [Sale] { forgetful ? [] : sold.indices.filter { !sold[$0].back && shelf[sold[$0].item]?.lasts == true }.map(sale) }
    func latest(_ id: String) async -> Sale? { behind ? nil : sold.indices.last { sold[$0].item == id && (!forgetful || sold[$0].back) }.map(sale) }
    func unfinished() async -> [Sale] { sold.indices.filter { !sold[$0].finished }.map(sale) }
    func sync() async throws {
        sheets.append("password")
        if case .throwing(let trouble)? = next.first { next.removeFirst(); throw trouble }
        forgetful = false
    }
    func listen(_ heard: @escaping @MainActor (Sale) async -> Void) async {
        hears = heard
        for at in sold.indices where !sold[at].finished { await heard(sale(at)) }      // as Apple does, once, at launch
    }

    /// A sheet left up (`hold`): wait for it, and then the person closes it.
    func sheetIsUp() async { while held == nil { await Task.yield() } }
    func letGo() { held?.resume(); held = nil }
    /// A sale made somewhere else.
    @discardableResult func elsewhere(_ id: String) async -> Int { let at = make(id); await hears?(sale(at)); return at }
    func again(_ at: Int) async { await hears?(sale(at)) }
    func refund(_ at: Int) async { sold[at].back = true; await hears?(sale(at)) }
    func make(_ id: String) -> Int { count += 1; sold.append(Sold1(number: "\(count)", item: id)); return sold.count - 1 }
    private func sale(_ at: Int) -> Sale {
        let one = sold[at]
        return Sale(number: one.number, item: one.item, takenBack: one.back) { self.sold[at].finished = true; self.atFinish.append((one.item, self.honoured(one.item))) }
    }
}
