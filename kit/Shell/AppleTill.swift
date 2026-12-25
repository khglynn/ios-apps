import StoreKit
import UIKit

/// Apple's own purchases (StoreKit 2), in the words Shop.swift uses. No rules in here: those are in Shop.swift, where they're tested.
/// This half only runs on a phone or in the Simulator (kit/ShopChecks).
@MainActor final class AppleTill: Till {
    private var products: [String: Product] = [:]
    private var scene: UIWindowScene? { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState != .background } }

    var open: Bool { AppStore.canMakePayments }

    func tags(for ids: [String]) async throws -> [String: Tag] {
        var tags: [String: Tag] = [:]
        do {
            for one in try await Product.products(for: ids) {
                products[one.id] = one
                tags[one.id] = Tag(name: one.displayName, price: one.displayPrice, kind: Self.kind(one))
            }
        } catch { throw Self.trouble(error) }
        return tags
    }
    private static func kind(_ one: Product) -> Shop.Item.Kind? {
        switch one.type {
        case .consumable: return .tip
        case .nonConsumable: return .forever
        case .autoRenewable: if let every = one.subscription?.subscriptionPeriod, every.unit == .month, every.value == 1 { return .monthly }; return nil
        default: return nil
        }
    }

    func sell(_ id: String) async throws -> Sold {
        guard let product = products[id], let scene else { throw TillTrouble.other }
        do {
            let result: Product.PurchaseResult
            if #available(iOS 17, *) { result = try await product.purchase(confirmIn: scene) } else { result = try await product.purchase() }
            switch result {
            case .success(let signed): return Self.sale(signed).map(Sold.yes) ?? .unsure
            case .pending: return .waiting
            case .userCancelled: return .closed
            @unknown default: return .unsure
            }
        } catch { throw Self.trouble(error) }
    }

    func manage() async throws {
        // The sheet isn't there when an iPhone app runs on a Mac. This page is the same thing.
        guard !ProcessInfo.processInfo.isiOSAppOnMac else { await UIApplication.shared.open(URL(string: "https://apps.apple.com/account/subscriptions")!); return }
        guard let scene else { throw TillTrouble.other }
        do {
            if #available(iOS 17, *), let group = products.values.lazy.compactMap({ $0.subscription?.subscriptionGroupID }).first {
                try await AppStore.showManageSubscriptions(in: scene, subscriptionGroupID: group)
            } else { try await AppStore.showManageSubscriptions(in: scene) }
        } catch { throw Self.trouble(error) }
    }

    func owned() async -> [Sale] {
        var all: [Sale] = []
        for await signed in Transaction.currentEntitlements where (try? signed.payloadValue)?.productType == .nonConsumable { all += [Self.sale(signed)].compactMap { $0 } }
        return all
    }
    func monthly() async -> Monthly? {
        var on: Monthly?
        for await signed in Transaction.currentEntitlements {
            guard case .verified(let one) = signed, one.productType == .autoRenewable, let paid = one.expirationDate else { continue }
            var mine = Monthly(item: one.productID, since: one.originalPurchaseDate, until: paid)
            if case .verified(let next)? = await one.subscriptionStatus?.renewalInfo {
                mine.renews = next.willAutoRenew
                if let id = next.autoRenewPreference, id != one.productID, next.willAutoRenew { mine.next = id }
                // Days Apple gives a card that failed, if they're turned on for the app.
                if let grace = next.gracePeriodExpirationDate, grace > paid { mine = Monthly(item: mine.item, since: mine.since, until: grace, renews: mine.renews, next: mine.next) }
            }
            if on.map({ $0.until < mine.until }) ?? true { on = mine }
        }
        return on
    }
    func latest(_ id: String) async -> Sale? { await Transaction.latest(for: id).flatMap(Self.sale) }
    func unfinished() async -> [Sale] {
        var all: [Sale] = []
        for await signed in Transaction.unfinished { all += [Self.sale(signed)].compactMap { $0 } }
        return all
    }
    func sync() async throws { do { try await AppStore.sync() } catch { throw Self.trouble(error) } }
    func listen(_ heard: @escaping @MainActor (Sale) async -> Void) async {
        for await signed in Transaction.updates { if let sale = Self.sale(signed) { await heard(sale) } }
    }
    func watch(_ changed: @escaping @MainActor () async -> Void) async {
        for await _ in Product.SubscriptionInfo.Status.updates { await changed() }
    }

    /// Nil when Apple's signature doesn't check out. That sale is left unfinished, so Apple hands it over again.
    private static func sale(_ signed: VerificationResult<Transaction>) -> Sale? {
        guard case .verified(let one) = signed else { return nil }
        // A month they moved up from is over the moment the bigger one starts, whatever day it was paid up to.
        return Sale(number: String(one.id), item: one.productID, takenBack: one.revocationDate != nil, since: one.originalPurchaseDate,
                    until: one.isUpgraded ? one.purchaseDate : one.expirationDate) { await one.finish() }
    }

    private static func trouble(_ error: Error) -> TillTrouble {
        switch error {
        case StoreKitError.userCancelled: .closed
        case StoreKitError.networkError, is URLError: .signal
        case Product.PurchaseError.purchaseNotAllowed: .off
        default: .other
        }
    }
}
