import StoreKit
import UIKit

/// Apple's own purchases (StoreKit 2), in the words Shop.swift uses. No rules in here: those are in Shop.swift, where they're tested.
/// This half only runs on a phone or in the Simulator (kit/ShopChecks).
@MainActor final class AppleTill: Till {
    private var products: [String: Product] = [:]

    var open: Bool { AppStore.canMakePayments }

    func tags(for ids: [String]) async throws -> [String: Tag] {
        var tags: [String: Tag] = [:]
        do {
            // Nothing here yet for what renews: SHOP.md, "Later".
            for one in try await Product.products(for: ids) where [.consumable, .nonConsumable].contains(one.type) {
                products[one.id] = one
                tags[one.id] = Tag(name: one.displayName, price: one.displayPrice, lasts: one.type == .nonConsumable)
            }
        } catch { throw Self.trouble(error) }
        return tags
    }

    func sell(_ id: String) async throws -> Sold {
        guard let product = products[id], let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState != .background }) else { throw TillTrouble.other }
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

    func owned() async -> [Sale] {
        var all: [Sale] = []
        for await signed in Transaction.currentEntitlements where (try? signed.payloadValue)?.productType == .nonConsumable { all += [Self.sale(signed)].compactMap { $0 } }
        return all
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

    /// Nil when Apple's signature doesn't check out. That sale is left unfinished, so Apple hands it over again.
    private static func sale(_ signed: VerificationResult<Transaction>) -> Sale? {
        guard case .verified(let one) = signed else { return nil }
        return Sale(number: String(one.id), item: one.productID, takenBack: one.revocationDate != nil) { await one.finish() }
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
