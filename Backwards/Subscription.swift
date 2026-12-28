import StoreKit
import SwiftUI

@MainActor
final class SubscriptionStore: ObservableObject {
    static let productID = "com.czarina28.backwards.unlimited.weekly"
    @Published private(set) var product: Product?
    @Published private(set) var entitled = false
    @Published private(set) var loading = true
    @Published private(set) var busy = false
    @Published var message: String?
    private var listener: Task<Void, Never>?
    private var expiryWatcher: Task<Void, Never>?

    func start() async {
        if listener == nil {
            listener = Task { [weak self] in
                for await update in Transaction.updates {
                    guard let self else { return }
                    if case .verified(let transaction) = update, transaction.productID == Self.productID {
                        await self.refresh()
                        await transaction.finish()
                    }
                }
            }
        }
        await refresh()
        await loadProduct()
    }

    func loadProduct() async {
        loading = true
        defer { loading = false }
        do {
            product = try await Product.products(for: [Self.productID]).first
            if product == nil { message = "Subscription unavailable. Please try again later." }
            else { message = nil }
        } catch { message = "Could not connect to the App Store. Please try again." }
    }

    func refresh() async {
        var active = false
        var nextExpiry: Date?
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.productID,
               transaction.revocationDate == nil, !transaction.isUpgraded {
                active = true
                nextExpiry = transaction.expirationDate
            }
        }
        entitled = active
        expiryWatcher?.cancel()
        if let expiry = nextExpiry, expiry > Date() {
            let seconds = expiry.timeIntervalSinceNow + 1
            expiryWatcher = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(seconds)) }
                catch { return }
                await self?.refresh()
            }
        } else if active {
            // currentEntitlements also includes verified billing grace periods.
            expiryWatcher = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(60)) }
                catch { return }
                await self?.refresh()
            }
        }
    }

    func purchase() async {
        guard let product, !busy else { return }
        busy = true; message = nil
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result, transaction.productID == Self.productID else {
                    message = "The purchase could not be verified."; return
                }
                await refresh()
                await transaction.finish()
                if !entitled { message = "Purchase received. Access is not yet active. Try restoring purchases." }
            case .pending: message = "Purchase is pending Apple's approval."
            case .userCancelled: break
            @unknown default: message = "Unknown purchase status. Try restoring purchases."
            }
        } catch { message = "Purchase could not be completed. Please try again." }
    }

    func restore() async {
        guard !busy else { return }
        busy = true; message = nil
        defer { busy = false }
        do {
            try await AppStore.sync()
            await refresh()
            if !entitled { message = "No active BACKWARDS subscription was found." }
        } catch { message = "Could not restore purchases. Try again later." }
    }
}
