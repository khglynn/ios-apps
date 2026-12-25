import StoreKit
import StoreKitTest
import XCTest

/// AppleTill.swift with Apple's own test store behind it, in the Simulator, for each app that sells something. The rules themselves
/// are tested on any Mac (kit/test/shop); this is whether Apple behaves the way AppleTill says it does. kit/bin/simulator runs it.
/// Nothing here costs anything or reaches a real account.
@MainActor final class ShopChecks: XCTestCase {
    private var apple: SKTestSession!, shop: Shop!, said: [[String: Any]] = []
    private var small = "", large = ""

    override func setUp() async throws {
        continueAfterFailure = false
        let mine = Bundle(for: ShopChecks.self)
        apple = try SKTestSession(contentsOf: XCTUnwrap(mine.url(forResource: "Products", withExtension: "storekit")))
        apple.resetToDefaultState()
        apple.clearTransactions()
        apple.disableDialogs = true
        // Clearing takes Apple's store a moment, and what the check before this one bought would count here as a tip that's on.
        for _ in 0..<100 { if apple.allTransactions().isEmpty, await AppleTill().monthly() == nil { break }; try await Task.sleep(for: .milliseconds(100)) }
        let left = await AppleTill().monthly()
        XCTAssertNil(left, "the store never emptied")
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)/shop.json")
        shop = try XCTUnwrap(Shop(products: Data(contentsOf: XCTUnwrap(mine.url(forResource: "products", withExtension: "json"))), till: AppleTill(), file: file))
        said = []
        shop.say = { [weak self] in self?.said.append($0) }
        shop.start()
        await ask("look")
        let ids = items.compactMap { $0["id"] as? String }
        small = try XCTUnwrap(ids.first { $0.hasSuffix(".small") })
        large = try XCTUnwrap(ids.first { $0.hasSuffix(".large") })
    }
    override func tearDown() async throws {
        shop.stop()
        apple.clearTransactions()
    }

    func test1_EveryPriceComesFromApple() {
        XCTAssertEqual(said.last?["answer"] as? String, "prices")
        XCTAssertFalse(items.isEmpty)
        for one in items { XCTAssertNotNil(one["price"], "\(one["id"] ?? "") isn't what products.json says it is") }
        XCTAssertNil(on)
    }

    func test2_AMonthlyTipIsBoughtAndFinished() async {
        await expect("buy", small, "bought")
        XCTAssertEqual(on?["id"] as? String, small)
        await expect("buy", large, "refused owned")
        for await left in Transaction.unfinished { XCTFail("\(left.unsafePayloadValue.productID) was never finished") }
        await ask("look")
        XCTAssertEqual(on?["renews"] as? Bool, true, "Apple's list doesn't have it")
    }

    func test3_ItRenews_StopsAndRunsOut() async throws {
        await expect("buy", small, "bought")
        let first = try XCTUnwrap(on?["until"] as? Double), since = try XCTUnwrap(on?["since"] as? Double)
        try apple.forceRenewalOfSubscription(productIdentifier: small)
        await until("the next month never came") { (self.on?["until"] as? Double ?? 0) > first }
        XCTAssertEqual(try XCTUnwrap(on?["since"] as? Double), since, accuracy: 1000)
        try apple.disableAutoRenewForTransaction(identifier: XCTUnwrap(apple.allTransactions().last).identifier)
        await until("nobody said it was stopped") { self.on?["renews"] as? Bool == false }
        try apple.expireSubscription(productIdentifier: small)
        // Shop keeps it until the day it was paid up to, on purpose. Apple's own list is what has to let go here.
        for _ in 0..<100 { if await AppleTill().monthly() == nil { return }; try await Task.sleep(for: .milliseconds(100)) }
        XCTFail("Apple's list still has it")
    }

    func test4_AParentSaysYesLater() async throws {
        apple.askToBuyEnabled = true
        await expect("buy", small, "waiting")
        XCTAssertNil(on)
        try apple.approveAskToBuyTransaction(identifier: XCTUnwrap(apple.allTransactions().first { $0.pendingAskToBuyConfirmation }).identifier)
        await until("the parent's yes never came") { self.on != nil }
    }

    func test5_ARefund() async throws {
        await expect("buy", small, "bought")
        try apple.refundTransaction(identifier: XCTUnwrap(apple.allTransactions().last).identifier)
        await until("the refund never came") { self.on == nil }
    }

    func test6_BoughtOnAnotherPhone() async throws {
        try await apple.buyProduct(identifier: large)
        await until("it never came") { self.on?["id"] as? String == self.large }
    }

    /// Or a listener that hears nothing would pass every check above, by asking.
    func test7_AppleNearlyAlwaysSaysSoItself() {
        XCTAssertGreaterThan(Self.saidSo, Self.hadToAsk * 3)
    }

    // MARK: -

    private var items: [[String: Any]] { said.last?["items"] as? [[String: Any]] ?? [] }
    private var on: [String: Any]? { said.last?["monthly"] as? [String: Any] }
    @discardableResult private func ask(_ what: String, _ id: String? = nil) async -> String {
        var message: [String: Any] = ["do": what, "ask": Int.random(in: 1...1_000_000_000)]
        message["id"] = id
        await shop.hear(message)
        let last = said.last { $0["ask"] as? Int == message["ask"] as? Int }
        return [last?["answer"] as? String, last?["why"] as? String].compactMap { $0 }.joined(separator: " ")
    }
    private func expect(_ what: String, _ id: String, _ want: String, line: UInt = #line) async {
        let got = await ask(what, id)
        XCTAssertEqual(got, want, line: line)
    }
    /// Waits for Apple to say so. Its test store now and then never does (twice in 200, December 25, 2026: it had the sale and its list
    /// was right, and nothing came), so then it's asked, as the app asks each time it comes to the front. That has to be right.
    private func until(_ otherwise: String, line: UInt = #line, _ so: () -> Bool) async {
        for _ in 0..<100 { if so() { Self.saidSo += 1; return }; try? await Task.sleep(for: .milliseconds(100)) }
        let told = said.map { one in ["did", "answer", "why", "id"].compactMap { one[$0] as? String }.joined(separator: " ") }.joined(separator: ", "), had = await apples()
        await ask("look")
        XCTAssert(so(), "\(otherwise), not on the next look either. \(had). The page was told: \(told)", line: line)
        Self.hadToAsk += 1
        print("\(otherwise), and the next look had it right. \(had). The page was told: \(told)")
    }
    private static var saidSo = 0, hadToAsk = 0
    /// What Apple's side has when something didn't come, to tell its test store having a bad day from a mistake of ours.
    private func apples() async -> String {
        let made = apple.allTransactions().map { "\($0.productIdentifier)\($0.pendingAskToBuyConfirmation ? " (waiting)" : "")" }
        let asked = Date.now, on = await AppleTill().monthly(), left = await AppleTill().unfinished()
        return "Apple's store has \(made), its list says \(on.map { "\($0)" } ?? "nothing is on"), \(left.count) unfinished, and saying so took \(Date.now.timeIntervalSince(asked)) s"
    }
}
