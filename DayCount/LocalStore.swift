import Foundation

struct ReviewProgress: Codable {
    var dates: [CivilDay] = []
    var saved = false
    var shared = false
    var requestedVersion: String?

    mutating func record(_ day: CivilDay) {
        if dates.count < 3 && !dates.contains(day) { dates.append(day) }
    }

    func isReady(version: String) -> Bool {
        dates.count >= 3 && saved && shared && requestedVersion != version
    }
}

struct AppData: Codable {
    struct SampledTheme: Codable {
        let eventID: UUID
        let theme: CardTheme
    }

    var schemaVersion = 1
    var events: [Event] = []
    var widgetID: UUID?
    var widgetStyle: DayWidgetStyle?
    var review = ReviewProgress()
    var coreReviewProgress: CoreReviewProgress?
    var firstPaywallPending: Bool?
    var sampledFeatures: Set<PremiumFeature>?
    var sampledTheme: SampledTheme?
    var sampledWidgetStyle: DayWidgetStyle?

    mutating func recordSample(_ feature: PremiumFeature) {
        sampledFeatures = (sampledFeatures ?? []).union([feature])
    }
}

enum PremiumFeature: String, Codable, CaseIterable, Hashable {
    case batchExport, dateFile, shareCode, theme, advanceReminder, widgetStyle, widgetSizes, lockScreenWidgets
}

enum PremiumAccess: Equatable { case unlocked, sample, locked }

actor LocalStore {
    private let directory: URL
    private var widgetRevision = 0
    private var file: URL { directory.appendingPathComponent("dates.json") }

    init(directory: URL) { self.directory = directory }

    func load(reset: Bool = false) throws -> AppData {
        try loadExisting(reset: reset) ?? AppData()
    }

    func loadExisting(reset: Bool = false) throws -> AppData? {
        if reset {
            do { try FileManager.default.removeItem(at: file) }
            catch let failure as CocoaError where failure.code == .fileNoSuchFile { }
        }
        let decoded: AppData
        do {
            decoded = try JSONDecoder().decode(AppData.self, from: Data(contentsOf: file))
        } catch let failure as CocoaError where failure.code == .fileReadNoSuchFile {
            return nil
        }
        guard decoded.schemaVersion == 1, Set(decoded.events.map(\.id)).count == decoded.events.count,
              decoded.events.allSatisfy({ $0.card.isValid }) else { throw DateCardError.invalid }
        return decoded
    }

    func save(_ data: AppData) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(data).write(to: file, options: .atomic)
    }

    func syncWidget(_ data: AppData, previewDay: CivilDay?, access: WidgetSnapshot.Access, revision: Int) throws {
        guard revision > widgetRevision else { return }
        try WidgetSnapshot(events: data.events, selected: data.widgetID, previewDay: previewDay,
                           access: access, style: data.widgetStyle, sampledStyle: data.sampledWidgetStyle).write()
        widgetRevision = revision
    }
}
