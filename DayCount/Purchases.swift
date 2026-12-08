import Foundation
import Security
import StoreKit

private actor TrialVault {
    private let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.hgsldswk.daycount.trial",
        kSecAttrAccount as String: "paid-first-open"
    ]

    func load() -> Entitlement? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        if SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
           let bytes = result as? Data, let entitlement = try? JSONDecoder().decode(Entitlement.self, from: bytes) {
            return entitlement
        }
        return nil
    }

    func save(_ value: Entitlement) {
        var dates = value
        dates.purchasedPro = false
        guard let bytes = try? JSONEncoder().encode(dates) else { return }
        let attributes = [kSecValueData as String: bytes]
        if SecItemUpdate(query as CFDictionary, attributes as CFDictionary) == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = bytes
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(item as CFDictionary, nil)
        }
    }
}

@MainActor
final class Purchases: ObservableObject {
    @Published private(set) var entitlement: Entitlement?
    @Published private(set) var proProduct: Product?
    @Published private(set) var busy = false
    @Published var message: String?
    private(set) var didLoadEntitlements = false
    private(set) var hadSavedEntitlement = false

    private let proID = Bundle.main.object(forInfoDictionaryKey: "DayCountProProductID") as? String ?? "com.hgsldswk.daycount.pro"
    private let trialID = Bundle.main.object(forInfoDictionaryKey: "DayCountTrialProductID") as? String ?? "com.hgsldswk.daycount.trial"
    private let vault = TrialVault()
    private var listener: Task<Void, Never>?
    private var revision = 0
    private var testMode = false

    deinit { listener?.cancel() }

    func start(now: Date, testing: Bool, legacyTrialStart: Date?, testPurchased: Bool = false) async {
        defer { didLoadEntitlements = true }
        testMode = testing
        if testing {
            if testPurchased {
                entitlement = Entitlement(firstOpen: now, purchasedPro: true)
            } else if let legacyTrialStart {
                entitlement = Entitlement(firstOpen: legacyTrialStart, trialDays: Entitlement.legacyTrialDays)
            } else {
                entitlement = Entitlement(firstOpen: now)
            }
            if ProcessInfo.processInfo.arguments.contains("-new-user") { entitlement?.looseLimit = false }  // UI 测试：12-07 后新装用户
            return
        }
        let previous = await vault.load()
        hadSavedEntitlement = previous != nil
        var saved = previous ?? Entitlement(firstOpen: now)
        if !Launch.isFree && saved.proStartedAt == nil {
            saved.proStartedAt = now
        }
        entitlement = saved
        await resolveLooseLimit()
        guard !Launch.isFree else { return }
        listener = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard !Task.isCancelled else { return }
                if case .verified(let transaction) = result,
                   self?.proID == transaction.productID || self?.trialID == transaction.productID {
                    await self?.apply(transaction)
                }
            }
        }
        await refresh(persist: hadSavedEntitlement)
    }

    private func resolveLooseLimit() async {
        guard var value = entitlement, value.looseLimit == nil else { return }
        var original: String?
        if let result = try? await AppTransaction.shared, case .verified(let tx) = result {
            original = tx.originalAppVersion
        }
        value.resolveLooseLimit(originalAppVersion: original)
        guard value.looseLimit != nil else { return }
        entitlement = value
        if hadSavedEntitlement { await vault.save(value) }
    }

    func saveFirstOpen() async {
        guard !testMode, !hadSavedEntitlement, let entitlement else { return }
        await vault.save(entitlement)
    }

    func refresh(persist: Bool = true) async {
        guard !testMode, !Launch.isFree else { return }
        revision += 1
        let stamp = revision
        var pro = false
        var trial: Date?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, transaction.revocationDate == nil else { continue }
            if transaction.productID == proID { pro = true }
            if transaction.productID == trialID {
                trial = min(trial ?? transaction.originalPurchaseDate, transaction.originalPurchaseDate)
            }
        }
        guard revision == stamp, var value = entitlement else { return }
        value.purchasedPro = pro
        if let trial { value.restoreLegacyTrial(originalPurchaseDate: trial) }
        entitlement = value
        if persist { await vault.save(value) }
    }

    func loadProProduct() async {
        guard !testMode, !Launch.isFree, proProduct == nil, !busy else { return }
        message = nil
        do {
            proProduct = try await Product.products(for: [proID]).first
            if proProduct == nil { message = L.t("purchase.catalog-error") }
        } catch { message = L.t("purchase.catalog-error") }
    }

    func purchasePro() async {
        guard !busy, let proProduct else { return }
        busy = true
        defer { busy = false }
        do {
            switch try await proProduct.purchase() {
            case .success(.verified(let transaction)): await apply(transaction)
            case .success(.unverified): message = L.t("purchase.verify-error")
            case .pending: message = L.t("purchase.pending")
            case .userCancelled: break
            @unknown default: message = L.t("purchase.verify-error")
            }
        } catch { message = L.t("purchase.error") }
    }

    func restore() async {
        guard !busy, !Launch.isFree else { return }
        busy = true
        defer { busy = false }
        if testMode {
            var value = entitlement ?? Entitlement()
            value.purchasedPro = true
            entitlement = value
            message = L.t("purchase.restored")
            return
        }
        do {
            try await AppStore.sync()
            await refresh()
            message = L.t(entitlement?.purchasedPro == true || entitlement?.trialClaimedAt != nil
                          ? "purchase.restored" : "purchase.none")
        } catch { message = L.t("purchase.restore-error") }
    }

    private func apply(_ transaction: StoreKit.Transaction) async {
        revision += 1
        if var value = entitlement, transaction.revocationDate == nil {
            if transaction.productID == proID { value.purchasedPro = true }
            if transaction.productID == trialID {
                value.restoreLegacyTrial(originalPurchaseDate: transaction.originalPurchaseDate)
            }
            entitlement = value
            await vault.save(value)
        }
        await transaction.finish()
        await refresh()
    }
}
