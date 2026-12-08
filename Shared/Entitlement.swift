import Foundation

struct Entitlement: Codable, Equatable {
    static let legacyTrialDays = 30
    static let freeEventLimit = 1
    static let legacyFreeEventLimit = 5
    static let lastLooseBuild = 312

    static func isLooseUser(originalAppVersion: String?) -> Bool? {
        guard let raw = originalAppVersion else { return nil }
        guard let build = Int(raw.trimmingCharacters(in: .whitespaces)) else { return true }
        return build <= lastLooseBuild
    }

    var firstOpen: Date
    var proStartedAt: Date?
    var trialClaimedAt: Date?
    var purchasedPro: Bool
    private(set) var trialDays: Int
    var looseLimit: Bool?

    init(firstOpen: Date = Date(), proStartedAt: Date? = nil, trialClaimedAt: Date? = nil,
         purchasedPro: Bool = false, trialDays: Int = 0) {
        self.firstOpen = firstOpen
        self.proStartedAt = proStartedAt
        self.trialClaimedAt = trialClaimedAt
        self.purchasedPro = purchasedPro
        self.trialDays = trialDays
    }

    private enum CodingKeys: String, CodingKey {
        case firstOpen, proStartedAt, trialClaimedAt, purchasedPro, trialDays, looseLimit
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        firstOpen = try values.decode(Date.self, forKey: .firstOpen)
        proStartedAt = try values.decodeIfPresent(Date.self, forKey: .proStartedAt)
        trialClaimedAt = try values.decodeIfPresent(Date.self, forKey: .trialClaimedAt)
        purchasedPro = try values.decode(Bool.self, forKey: .purchasedPro)
        trialDays = try values.decodeIfPresent(Int.self, forKey: .trialDays) ?? Self.legacyTrialDays
        looseLimit = try values.decodeIfPresent(Bool.self, forKey: .looseLimit)
    }

    var trialStart: Date {
        let firstPaidOpen = proStartedAt ?? firstOpen
        return min(firstPaidOpen, trialClaimedAt ?? firstPaidOpen)
    }
    var trialEnd: Date { trialStart.addingTimeInterval(Double(trialDays) * 86_400) }

    mutating func restoreLegacyTrial(originalPurchaseDate: Date) {
        trialDays = Self.legacyTrialDays
        trialClaimedAt = min(trialClaimedAt ?? originalPurchaseDate, originalPurchaseDate)
    }

    func remainingDays(at now: Date) -> Int {
        guard trialDays > 0, now >= trialStart, now < trialEnd else { return 0 }
        return Int(ceil(trialEnd.timeIntervalSince(now) / 86_400))
    }

    func hasPro(at now: Date, free: Bool = Launch.isFree) -> Bool {
        free || purchasedPro || (trialDays > 0 && now >= trialStart && now < trialEnd)
    }

    func pinLimit(at now: Date) -> Int { hasPro(at: now) ? 3 : 1 }

    var eventLimit: Int { looseLimit == false ? Self.freeEventLimit : Self.legacyFreeEventLimit }

    mutating func resolveLooseLimit(originalAppVersion: String?) {
        guard looseLimit == nil, let loose = Self.isLooseUser(originalAppVersion: originalAppVersion) else { return }
        looseLimit = loose
    }

    func allowsAdding(_ count: Int, to existing: Int, at now: Date) -> Bool {
        count == 0 || hasPro(at: now) || count <= eventLimit - existing
    }

    var widgetAccess: WidgetSnapshot.Access {
        if purchasedPro || Launch.isFree { return .permanent }
        return trialDays > 0 ? .legacy(start: trialStart, end: trialEnd) : .free
    }
}
