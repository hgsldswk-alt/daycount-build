import StoreKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import UserNotifications

extension UTType {
    static let dateCard = UTType(exportedAs: "com.hgsldswk.daycount.datecard", conformingTo: .json)
}

struct ImportItem: Identifiable {
    let id = UUID()
    let cards: [DateCard]
    var illustration: UIImage?
}

@main
struct DayCountApp: App {
    @UIApplicationDelegateAdaptor(NotificationDelegate.self) private var notifications

    var body: some Scene {
        WindowGroup { RootView() }
    }
}

final class NotificationDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

@MainActor
struct RootView: View {
    @StateObject private var model: DayModel
    @StateObject private var purchases: Purchases
    @Environment(\.scenePhase) private var phase
    @Environment(\.requestReview) private var requestReview

    @State private var selection: UUID?
    @State private var editor: EditorRoute?
    @State private var help = false
    @State private var settings = false
    @State private var paywall = false
    @State private var startupInProgress = false
    @State private var startupReady = false
    @State private var firstPaywall = false
    @State private var widgetLink: WidgetOption?
    @State private var sampleAction: (() -> Void)?
    @State private var code = false
    @State private var importer = false
    @State private var imported: ImportItem?
    @State private var activity: SharePayload?
    @State private var shareRequested = false
    @State private var reviewTask: Task<Void, Never>?
    @State private var pendingURL: URL?
    @State private var sharing = false
    @State private var demoImage: UIImage?
    @State private var pastedCards: [DateCard]?

    init() {
        let purchases = Purchases()
        _purchases = StateObject(wrappedValue: purchases)
        _model = StateObject(wrappedValue: DayModel(purchases: purchases))
    }

    private var modalOpen: Bool {
        !startupReady || editor != nil || help || settings || paywall || code || importer || imported != nil || activity != nil
            || sharing || model.message != nil || sampleAction != nil
    }

    var body: some View {
        content
            .foregroundStyle(Palette.ink)
            .background(Palette.paper.ignoresSafeArea())
            .tint(Palette.accent)
            .environment(\.calendar, model.calendar)
            .reviewAfterCoreAction(when: model.ready && !model.saving && !model.testing && selection == nil && !modalOpen && pendingURL == nil && pastedCards == nil, alreadyRequested: model.reviewedThisVersion) { requestReview(); Task { await model.markReviewRequested() } }
            .task { await startApp() }
            .onChange(of: model.widgetAccess) { _, _ in
                Task { await model.updateWidget() }
            }
            .onChange(of: phase) { _, value in
                if value == .active && startupReady {
                    Task {
                        await model.activate()
                        queueReview()
                        if purchases.didLoadEntitlements { await purchases.refresh() }
                    }
                } else {
                    reviewTask?.cancel()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                Task { await model.activate(); queueReview() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
                Task { await model.activate(); queueReview() }
            }
            .onChange(of: selection) { _, _ in
                shareRequested = false
                demoImage = nil
                queueReview()
            }
            .onChange(of: modalOpen) { _, _ in queueReview() }
            .onOpenURL { url in
                if startupReady { open(url) }
                else { pendingURL = url }
            }
            .sheet(item: $editor) { route in
                EventEditor(model: model, purchases: purchases, event: route.event)
            }
            .sheet(isPresented: $help) { HelpView() }
            .sheet(isPresented: $settings, onDismiss: { widgetLink = nil }) {
                SettingsView(model: model, purchases: purchases, requestedWidget: $widgetLink)
            }
            .sheet(isPresented: $paywall) { PaywallView(purchases: purchases, now: model.currentTime) }
            .fullScreenCover(isPresented: $firstPaywall, onDismiss: finishStartup) {
                PaywallView(purchases: purchases, now: model.currentTime, firstOpen: true)
            }
            .sheet(isPresented: $code, onDismiss: {
                if let cards = pastedCards {
                    pastedCards = nil
                    imported = ImportItem(cards: cards)
                }
            }) {
                CodeEntry { cards in
                    pastedCards = cards
                    code = false
                }
            }
            .sheet(item: $imported) { item in
                ImportPreview(model: model, purchases: purchases, item: item)
            }
            .sheet(item: $activity) { payload in
                ActivitySheet(payload: payload) { success in
                    activity = nil
                    if let directory = payload.directory { removeExport(directory) }
                    if success { Task { await model.completedShare(); queueReview() } }
                }
            }
            .fileImporter(isPresented: $importer, allowedContentTypes: [.dateCard]) { result in
                switch result {
                case .success(let url): importFile(url)
                case .failure: model.message = L.t("import.invalid")
                }
            }
            .alert(L.t("notice.title"), isPresented: Binding(
                get: { model.message != nil }, set: { if !$0 { model.message = nil } }
            )) {
                Button(L.t("common.ok"), role: .cancel) { model.message = nil }
            } message: {
                Text(model.message ?? "")
            }
            .premiumSamplePrompt($sampleAction)
    }

    @ViewBuilder
    private var content: some View {
        if !model.ready {
            if model.loadFailed {
                VStack(spacing: 12) {
                    Text(L.t("error.read"))
                    Button(L.t("common.retry")) { Task { await startApp() } }
                        .accessibilityIdentifier("home.retry")
                }.padding()
            } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
        } else if !startupReady {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let selection, let event = model.event(selection) {
            EventDetail(model: model, purchases: purchases, event: event, shareRequested: shareRequested,
                        back: { self.selection = nil }, edit: { editor = EditorRoute(event: event) },
                        unlock: { paywall = true }, shareImage: { requestImage(event) },
                        shareFile: { offerFiles([event.card], feature: .dateFile, demoEvent: event) },
                        copy: {
                            requestPremium(model.premiumAccess(.shareCode), prompt: $sampleAction,
                                           unlock: { paywall = true }) { copyCode(event) }
                        }, copyTopic: { copyTopic() }, deleted: { self.selection = nil })
        } else {
            HomeView(model: model, open: { selection = $0 }, create: create,
                     importCode: { code = true }, importFile: { importer = true }, help: { help = true },
                     settings: { settings = true },
                     unlock: { paywall = true }, export: { offerFiles(model.ordered.map(\.card), feature: .batchExport) },
                     review: { requestReview() }, shareRequested: shareRequested)
        }
    }

    private func startApp() async {
        guard !startupReady, !firstPaywall, !startupInProgress else { return }
        startupInProgress = true
        defer { startupInProgress = false }
        if !purchases.didLoadEntitlements {
            await purchases.start(now: model.now, testing: model.testing, legacyTrialStart: model.legacyTrialStart,
                                  testPurchased: model.testPurchased)
        }
        await model.start()
        guard model.ready else { return }
        await purchases.saveFirstOpen()
        if await model.takeFirstPaywall() { firstPaywall = true }
        else { finishStartup() }
    }

    private func finishStartup() {
        startupReady = true
        if let pendingURL {
            self.pendingURL = nil
            open(pendingURL)
        } else if model.startPaywall { paywall = true }
        queueReview()
    }

    private func create() {
        if model.canAddEvents() { editor = EditorRoute(event: nil) }
        else { paywall = true }
    }

    private func open(_ url: URL) {
        if url.isFileURL { importFile(url); return }
        guard url.scheme == "daycount" else { return }
        if url.host == "premium-widget" {
            let option: WidgetOption = url.lastPathComponent == "lockscreen" ? .lockscreen : .sizes
            if !settings && model.premiumAccess(option.feature) == .locked { paywall = true }
            else {
                widgetLink = option
                settings = true
            }
            return
        }
        guard url.host == "event" else { return }
        selection = UUID(uuidString: url.lastPathComponent).flatMap { model.event($0)?.id }
    }

    private func importFile(_ url: URL, illustration: UIImage? = nil) {
        Task {
            do {
                let cards = try await Task.detached(priority: .userInitiated) { try ShareFiles.read(url) }.value
                imported = ImportItem(cards: cards, illustration: illustration)
            } catch {
                model.message = importError(error)
            }
        }
    }

    private func requestImage(_ event: Event) {
        guard !sharing else { return }
        sharing = true
        shareRequested = false
        Task {
            defer { sharing = false }
            do {
                let image = try ShareImage.render(event: event, today: model.today, url: ShareImage.downloadURL,
                                                  theme: model.theme(for: event))
                let file = try await Task.detached(priority: .userInitiated) { try ShareFiles.writePNG(image) }.value
                if model.storeDemo { demoImage = image }
                let directory = file.deletingLastPathComponent()
                let reading = model.dayReading(event)
                presentShare(SharePayload(
                    items: [file, L.f("share.caption", event.title, reading.text, L.t("share.hashtag"))],
                    directory: directory
                ))
                if model.testing { removeExport(directory) }
            } catch { model.message = L.t("error.share") }
        }
    }

    private func offerFiles(_ cards: [DateCard], feature: PremiumFeature, demoEvent: Event? = nil) {
        guard !cards.isEmpty, !sharing else { return }
        requestPremium(model.premiumAccess(feature), prompt: $sampleAction, unlock: { paywall = true }) {
            requestFiles(cards, feature: feature, demoEvent: demoEvent)
        }
    }

    private func requestFiles(_ cards: [DateCard], feature: PremiumFeature, demoEvent: Event?) {
        guard !sharing else { return }
        guard model.premiumAccess(feature) != .locked else { paywall = true; return }
        sharing = true
        shareRequested = false
        Task {
            defer { sharing = false }
            do {
                let files = try await Task.detached(priority: .userInitiated) { try ShareFiles.write(cards) }.value
                guard let file = files.first else { return }
                let directory = file.deletingLastPathComponent()
                guard await model.usePremiumFeature(feature) else {
                    removeExport(directory)
                    if model.premiumAccess(feature) == .locked { paywall = true }
                    return
                }
                let items: [Any] = files
                presentShare(SharePayload(items: items + [L.t("share.file-caption")], directory: directory))
                let loopback = model.testing && ProcessInfo.processInfo.arguments.contains("-loopback-file")
                if demoEvent != nil && ((model.storeDemo && demoImage != nil) || loopback) {
                    let importedCards = try await Task.detached { try ShareFiles.read(file) }.value
                    imported = ImportItem(cards: importedCards, illustration: demoImage)
                }
                if model.testing { removeExport(directory) }
            } catch { model.message = importError(error, fallback: "error.share") }
        }
    }

    private func presentShare(_ payload: SharePayload) {
        if model.testing { shareRequested = true }
        else { activity = payload }
    }

    private func removeExport(_ directory: URL) {
        Task.detached(priority: .utility) { try? FileManager.default.removeItem(at: directory) }
    }

    private func copyCode(_ event: Event) {
        guard !sharing else { return }
        sharing = true
        Task {
            defer { sharing = false }
            do {
                let code = try DateCardCodec.code(event.card)
                if await model.usePremiumFeature(.shareCode) {
                    UIPasteboard.general.string = code
                    model.message = L.t("share.copied")
                } else if model.premiumAccess(.shareCode) == .locked { paywall = true }
            } catch { model.message = L.t("error.share") }
        }
    }

    private func copyTopic() {
        UIPasteboard.general.string = L.t("share.hashtag")
        model.message = L.t("share.topic-copied")
    }

    private func queueReview() {
        reviewTask?.cancel()
        guard phase == .active, selection == nil, !modalOpen, !model.testing else { return }
        reviewTask = Task {
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            guard !Task.isCancelled, phase == .active, selection == nil, !modalOpen else { return }
            model.requestSharedReview { requestReview() }
        }
    }
}

func importError(_ failure: Error, fallback: String = "import.invalid") -> String {
    switch failure as? DateCardError {
    case .version: return L.t("import.version")
    case .limit: return L.t("import.limit")
    default: return L.t(fallback)
    }
}
