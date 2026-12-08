import Foundation
import CoreImage
import XCTest
@testable import DayCount

final class CoreTests: XCTestCase {
    func testHolidayPresetsResolveNextOccurrence() {
        XCTAssertEqual(Holiday.christmas.next(onOrAfter: CivilDay(2026, 12, 6)), CivilDay(2026, 12, 25))
        XCTAssertEqual(Holiday.christmas.next(onOrAfter: CivilDay(2026, 12, 25)), CivilDay(2026, 12, 25))
        XCTAssertEqual(Holiday.christmas.next(onOrAfter: CivilDay(2026, 12, 26)), CivilDay(2027, 12, 25))
        XCTAssertEqual(Holiday.newYear.next(onOrAfter: CivilDay(2026, 12, 6)), CivilDay(2027, 1, 1))
        XCTAssertEqual(Holiday.halloween.next(onOrAfter: CivilDay(2026, 11, 1)), CivilDay(2027, 10, 31))
        XCTAssertEqual(Holiday.westernEaster(2024), CivilDay(2024, 3, 31))
        XCTAssertEqual(Holiday.westernEaster(2025), CivilDay(2025, 4, 20))
        XCTAssertEqual(Holiday.westernEaster(2027), CivilDay(2027, 3, 28))
        XCTAssertEqual(Holiday.easter.next(onOrAfter: CivilDay(2026, 12, 6)), CivilDay(2027, 3, 28))
        let us = Holiday.Context(region: "US", language: "en")
        let brazil = Holiday.Context(region: "BR", language: "pt")
        let china = Holiday.Context(region: "CN", language: "zh")
        XCTAssertEqual(Holiday.valentines.next(onOrAfter: CivilDay(2026, 12, 6), context: us), CivilDay(2027, 2, 14))
        XCTAssertEqual(Holiday.valentines.next(onOrAfter: CivilDay(2026, 12, 6), context: brazil), CivilDay(2027, 6, 12))
        XCTAssertNotEqual(Holiday.valentines.title(for: brazil), Holiday.valentines.title(for: us))
        XCTAssertEqual(Holiday.lunarNewYear(2026), CivilDay(2026, 2, 17))
        XCTAssertEqual(Holiday.lunarNewYear(2027), CivilDay(2027, 2, 6))
        XCTAssertEqual(Holiday.lunarNewYear(2025), CivilDay(2025, 1, 29))
        XCTAssertTrue(Holiday.presets(for: china).contains(.lunarNewYear))
        XCTAssertFalse(Holiday.presets(for: us).contains(.lunarNewYear))
        for holiday in Holiday.allCases {
            for context in [us, brazil] {
                let title = holiday.title(for: context)
                XCTAssertFalse(title.hasPrefix("holiday."), "missing string for \(holiday) \(context.region)")
            }
        }
    }

    func testReadingsAndMilestones() {
        let today = CivilDay(2026, 11, 19)
        let yesterday = CivilDay(2026, 11, 18)
        let tomorrow = CivilDay(2026, 11, 20)
        let same = DayReading(kind: .countdown, target: today, today: today)
        XCTAssertEqual(same.state, .today)
        XCTAssertEqual(same.days, 0)
        XCTAssertNotNil(same.milestone(kind: .countdown))
        XCTAssertEqual(DayReading(kind: .countdown, target: yesterday, today: today).state, .passed)
        XCTAssertEqual(DayReading(kind: .countdown, target: tomorrow, today: today).state, .remaining)
        XCTAssertEqual(DayReading(kind: .elapsed, target: today, today: today).days, 0)
        XCTAssertEqual(DayReading(kind: .elapsed, target: tomorrow, today: today).state, .starts)
        for days in [30, 100, 365] {
            let milestone = DayReading(kind: .elapsed, target: today.adding(days: -days)!, today: today)
            XCTAssertEqual(milestone.days, days)
            XCTAssertNotNil(milestone.milestone(kind: .elapsed))
        }
        XCTAssertNotNil(DayReading(kind: .countdown, target: today.adding(days: 7)!, today: today).milestone(kind: .countdown))
    }

    func testCalendarYearsLeapDaysDSTAndTimeZones() throws {
        XCTAssertEqual(CivilDay(2026, 12, 31).distance(to: CivilDay(2027, 1, 1)), 1)
        XCTAssertEqual(CivilDay(2028, 2, 28).distance(to: CivilDay(2028, 3, 1)), 2)
        XCTAssertEqual(CivilDay(1900, 2, 28).distance(to: CivilDay(1900, 3, 1)), 1)
        XCTAssertFalse(CivilDay(1900, 2, 29).isValid)

        let newYork = CivilDay.localCalendar(try XCTUnwrap(TimeZone(identifier: "America/New_York")))
        for (day, hours) in [(CivilDay(2026, 3, 8), 23.0), (CivilDay(2026, 11, 1), 25.0)] {
            let start = try XCTUnwrap(day.date(in: newYork))
            let nextDay = try XCTUnwrap(day.adding(days: 1))
            let end = try XCTUnwrap(nextDay.date(in: newYork))
            XCTAssertEqual(end.timeIntervalSince(start) / 3600, hours)
            XCTAssertEqual(CivilDay(start, in: newYork).distance(to: CivilDay(end, in: newYork)), 1)
        }
        let tokyo = CivilDay.localCalendar(try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo")))
        let instant = try XCTUnwrap(CivilDay(2026, 11, 19).date(in: CivilDay.utc))
        let target = CivilDay(2026, 11, 20)
        XCTAssertEqual(CivilDay(instant, in: newYork).distance(to: target), 2)
        XCTAssertEqual(CivilDay(instant, in: tokyo).distance(to: target), 1)
        XCTAssertEqual(target, CivilDay(try XCTUnwrap(target.date(in: tokyo)), in: tokyo))
    }

    func testFeaturedOrderAndWidgetFallback() {
        let today = CivilDay(2026, 11, 19)
        let main = Event(title: "Pinned", kind: .countdown, day: CivilDay(2026, 12, 7), pin: 1)
        let near = Event(title: "Near", kind: .countdown, day: CivilDay(2026, 11, 20))
        let past = Event(title: "Past", kind: .elapsed, day: CivilDay(2026, 11, 15))
        let events = [past, near, main]
        XCTAssertEqual(Event.ordered(events, today: today).map(\.id), [main.id, near.id, past.id])
        let auto = WidgetSnapshot(events: events, selected: UUID()).card(today: today)
        XCTAssertEqual(auto?.id, Event.featured(events, today: today)?.id)
        XCTAssertEqual(auto?.reading(today: today), DayReading(kind: main.kind, target: main.day, today: today))
        XCTAssertEqual(WidgetSnapshot(events: events, selected: past.id).card(today: today)?.id, past.id)
        let automatic = WidgetSnapshot(events: [near, past], selected: nil)
        XCTAssertEqual(automatic.card(today: today)?.id, near.id)
        XCTAssertEqual(automatic.card(today: CivilDay(2026, 11, 21))?.id, near.id)
    }

    func testReminderEditRemovalPastAndZoneChange() throws {
        let utc = CivilDay.utc
        let tokyo = CivilDay.localCalendar(try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo")))
        let target = CivilDay(2026, 12, 7)
        let now = try XCTUnwrap(CivilDay(2026, 12, 1).date(in: utc))
        var event = Event(title: "Exam", kind: .countdown, day: target, sameDay: true, advance: 3)
        let first = ReminderPlan.plans(events: [event], now: now, calendar: utc)
        XCTAssertEqual(first.map(\.offset), [3, 0])
        XCTAssertEqual(first.last?.components.hour, 9)
        XCTAssertNil(first.last?.components.timeZone)
        let shifted = ReminderPlan.plans(events: [event], now: now, calendar: tokyo)
        XCTAssertEqual(first.last?.id, shifted.last?.id)
        XCTAssertEqual(try XCTUnwrap(first.last?.fireDate).timeIntervalSince(try XCTUnwrap(shifted.last?.fireDate)), 9 * 3600)

        event.day = CivilDay(2026, 12, 8)
        event.title = "New exam date"
        let updated = ReminderPlan.plans(events: [event], now: now, calendar: utc)
        XCTAssertEqual(updated.last?.id, first.last?.id)
        XCTAssertEqual(updated.last?.components.day, 8)
        XCTAssertEqual(updated.last?.title, "New exam date")
        let afterMorning = try XCTUnwrap(event.day.date(in: utc, hour: 10))
        XCTAssertTrue(ReminderPlan.plans(events: [event], now: afterMorning, calendar: utc).isEmpty)
        XCTAssertTrue(ReminderPlan.plans(events: [], now: now, calendar: utc).isEmpty)
        event.kind = .elapsed
        XCTAssertTrue(ReminderPlan.plans(events: [event], now: now, calendar: utc).isEmpty)
    }

    func testLegacyEntitlementWithoutTrialDaysKeepsOriginalThirtyDays() throws {
        let saved = Data(#"{"firstOpen":1000,"proStartedAt":2000,"purchasedPro":false}"#.utf8)
        let entitlement = try JSONDecoder().decode(Entitlement.self, from: saved)
        let paid = Date(timeIntervalSinceReferenceDate: 2000)
        XCTAssertEqual(entitlement.trialDays, 30)
        XCTAssertEqual(entitlement.trialStart, paid)
        XCTAssertEqual(entitlement.trialEnd, paid.addingTimeInterval(30 * 86_400))
        XCTAssertFalse(entitlement.hasPro(at: paid.addingTimeInterval(-1), free: false))
        XCTAssertEqual(entitlement.remainingDays(at: paid), 30)
        XCTAssertTrue(entitlement.hasPro(at: paid, free: false))
        XCTAssertEqual(entitlement.remainingDays(at: entitlement.trialEnd.addingTimeInterval(-1)), 1)
        XCTAssertTrue(entitlement.hasPro(at: entitlement.trialEnd.addingTimeInterval(-1), free: false))
        XCTAssertEqual(entitlement.remainingDays(at: entitlement.trialEnd), 0)
        XCTAssertFalse(entitlement.hasPro(at: entitlement.trialEnd, free: false))
        XCTAssertTrue(entitlement.allowsAdding(1, to: 100, at: entitlement.trialEnd.addingTimeInterval(-1)))
        XCTAssertFalse(entitlement.allowsAdding(1, to: 5, at: entitlement.trialEnd))
    }

    func testNewEntitlementStaysFreeUntilPurchased() throws {
        let open = Date(timeIntervalSinceReferenceDate: 2000)
        var entitlement = Entitlement(firstOpen: open, proStartedAt: open)
        XCTAssertEqual(entitlement.trialDays, 0)
        XCTAssertEqual(entitlement.trialEnd, open)
        XCTAssertEqual(entitlement.remainingDays(at: open), 0)
        XCTAssertFalse(entitlement.hasPro(at: open, free: false))
        XCTAssertFalse(entitlement.hasPro(at: open.addingTimeInterval(-1), free: false))
        XCTAssertFalse(entitlement.hasPro(at: open.addingTimeInterval(90 * 86_400), free: false))
        let reloaded = try JSONDecoder().decode(Entitlement.self, from: JSONEncoder().encode(entitlement))
        XCTAssertEqual(reloaded, entitlement)
        XCTAssertFalse(reloaded.hasPro(at: open, free: false))
        XCTAssertTrue(reloaded.allowsAdding(1, to: 4, at: open))
        XCTAssertFalse(reloaded.allowsAdding(2, to: 4, at: open))
        XCTAssertFalse(reloaded.allowsAdding(1, to: 7, at: open))
        XCTAssertTrue(reloaded.allowsAdding(0, to: 7, at: open))
        entitlement.purchasedPro = true
        XCTAssertTrue(entitlement.hasPro(at: open.addingTimeInterval(90 * 86_400), free: false))
        XCTAssertTrue(entitlement.allowsAdding(8, to: 10_000, at: open))
    }

    func testRestoringLegacyReceiptKeepsEarliestStartAndCannotRenewAccess() {
        let open = Date(timeIntervalSinceReferenceDate: 30 * 86_400)
        let original = open.addingTimeInterval(-7 * 86_400)
        var entitlement = Entitlement(firstOpen: open)
        entitlement.restoreLegacyTrial(originalPurchaseDate: original)
        XCTAssertEqual(entitlement.trialStart, original)
        XCTAssertEqual(entitlement.remainingDays(at: open), 23)
        XCTAssertTrue(entitlement.hasPro(at: open, free: false))
        let end = entitlement.trialEnd
        entitlement.restoreLegacyTrial(originalPurchaseDate: open)
        XCTAssertEqual(entitlement.trialEnd, end)
        XCTAssertFalse(entitlement.hasPro(at: end, free: false))
        var reinstalled = Entitlement(firstOpen: end)
        reinstalled.restoreLegacyTrial(originalPurchaseDate: original)
        XCTAssertFalse(reinstalled.hasPro(at: end, free: false))
    }

    func testExpiredStoragePreservesPinsRemindersAndWidgetSelection() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LocalStore(directory: directory)
        let open = Date(timeIntervalSince1970: 1000)
        let trial = Entitlement(firstOpen: open, trialDays: Entitlement.legacyTrialDays)
        XCTAssertEqual(trial.pinLimit(at: open), 3)
        XCTAssertEqual(trial.pinLimit(at: trial.trialEnd), 1)
        let event = Event(title: "Exam", kind: .countdown, day: CivilDay(2026, 12, 7), pin: 2, sameDay: true,
                          advance: 7, theme: .teal)
        try await store.save(AppData(events: [event], widgetID: event.id, widgetStyle: .gradient))
        let saved = try await store.load()
        XCTAssertEqual(saved.events, [event])
        XCTAssertEqual(saved.widgetID, event.id)
        XCTAssertEqual(saved.widgetStyle, .gradient)
    }

    func testWidgetSnapshotDecodesOldDataAndChecksExpiryAtDisplayTime() throws {
        let old = Data(#"{"cards":[{"id":"C4062A61-0D61-4ED0-8570-3D9E30145030","title":"Exam","kind":"countdown","day":{"year":2026,"month":12,"day":7}}]}"#.utf8)
        let oldSnapshot = try JSONDecoder().decode(WidgetSnapshot.self, from: old)
        let today = CivilDay(2026, 11, 19)
        let start = Date(timeIntervalSince1970: 2_000)
        XCTAssertEqual(oldSnapshot.card(today: today)?.title, "Exam")
        XCTAssertEqual(oldSnapshot.premiumAccess, .free)
        XCTAssertEqual(oldSnapshot.displayStyle(at: start), .classic)

        let trial = Entitlement(firstOpen: start, trialDays: Entitlement.legacyTrialDays)
        let snapshot = WidgetSnapshot(events: [], selected: nil, access: trial.widgetAccess, style: .gradient)
        let restored = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(snapshot))
        XCTAssertEqual(restored.premiumAccess.transitionDates, [start, trial.trialEnd])
        XCTAssertEqual(restored.displayStyle(at: start.addingTimeInterval(-1)), .classic)
        XCTAssertEqual(restored.displayStyle(at: start), .gradient)
        XCTAssertEqual(restored.displayStyle(at: trial.trialEnd), .classic)
        XCTAssertFalse(restored.premiumAccess.isUnlocked(at: trial.trialEnd))
        let bought = WidgetSnapshot(events: [], selected: nil, access: .permanent, style: .minimal)
        XCTAssertEqual(bought.displayStyle(at: trial.trialEnd), .minimal)
        let sampled = WidgetSnapshot(events: [], selected: nil, style: .gradient, sampledStyle: .gradient)
        let restoredSample = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(sampled))
        XCTAssertEqual(restoredSample.displayStyle(at: start), .gradient)
        XCTAssertFalse(restoredSample.premiumAccess.isUnlocked(at: start))
        let differentStyle = WidgetSnapshot(events: [], selected: nil, style: .minimal, sampledStyle: .gradient)
        XCTAssertEqual(differentStyle.displayStyle(at: start), .classic)
    }

    @MainActor
    func testSampledSettingsAndSeparateUsageSurviveRelaunch() async throws {
        let run = UUID().uuidString
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayCountUITests-" + run)
        defer { try? FileManager.default.removeItem(at: directory) }
        let arguments = ["-ui-testing", "-store-demo"]
        let environment = ["DAYCOUNT_TEST_RUN": run]
        let purchases = Purchases()
        let model = DayModel(purchases: purchases, arguments: arguments, environment: environment)
        await purchases.start(now: model.now, testing: true, legacyTrialStart: nil)
        await model.start()
        let event = try XCTUnwrap(model.data.events.first)
        let second = try XCTUnwrap(model.data.events.last)
        for feature in PremiumFeature.allCases { XCTAssertEqual(model.premiumAccess(feature), .sample) }

        await model.setTheme(.classic, for: event.id)
        await model.setWidgetStyle(.classic)
        await model.setReminder(event.id, advance: 2, editingAdvance: true)
        XCTAssertNil(model.data.sampledFeatures)

        await model.setTheme(.teal, for: event.id)
        await model.setTheme(.coral, for: second.id)
        await model.setWidgetStyle(.gradient)
        await model.setWidgetStyle(.minimal)
        await model.setReminder(event.id, advance: 3, editingAdvance: true)
        await model.setReminder(event.id, advance: 7, editingAdvance: true)
        let batch = await model.usePremiumFeature(.batchExport)
        let repeatBatch = await model.usePremiumFeature(.batchExport)
        XCTAssertTrue(batch)
        XCTAssertFalse(repeatBatch)
        XCTAssertFalse(model.hasPro)
        XCTAssertEqual(model.pinLimit, 1)
        XCTAssertNil(model.event(second.id)?.theme)

        let reloaded = DayModel(purchases: purchases, arguments: arguments, environment: environment)
        await reloaded.start()
        XCTAssertEqual(reloaded.premiumAccess(.batchExport), .locked)
        XCTAssertEqual(reloaded.premiumAccess(.dateFile), .sample)
        XCTAssertEqual(reloaded.premiumAccess(.shareCode), .sample)
        XCTAssertEqual(reloaded.premiumAccess(.lockScreenWidgets), .sample)
        XCTAssertEqual(reloaded.premiumAccess(.widgetSizes), .sample)
        XCTAssertEqual(reloaded.theme(for: try XCTUnwrap(reloaded.event(event.id))), .teal)
        XCTAssertEqual(reloaded.widgetStyle, .gradient)
        XCTAssertEqual(reloaded.event(event.id)?.advance, 3)

        await reloaded.setReminder(event.id, editingAdvance: true)
        await reloaded.setTheme(.classic, for: event.id)
        await reloaded.setWidgetStyle(.classic)
        XCTAssertNil(reloaded.event(event.id)?.advance)
        XCTAssertEqual(reloaded.premiumAccess(.advanceReminder), .locked)
        XCTAssertEqual(reloaded.premiumAccess(.theme), .locked)
        XCTAssertEqual(reloaded.premiumAccess(.widgetStyle), .locked)
        await purchases.restore()
        for feature in PremiumFeature.allCases { XCTAssertEqual(reloaded.premiumAccess(feature), .unlocked) }
    }

    @MainActor
    func testFirstPaywallPersistsAndExistingEmptyStoreIsExcluded() async throws {
        let run = UUID().uuidString
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayCountUITests-" + run)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LocalStore(directory: directory)
        let purchases = Purchases()
        let environment = ["DAYCOUNT_TEST_RUN": run]
        let arguments = ["-ui-testing", "-show-first-paywall"]
        let fresh = DayModel(purchases: purchases, arguments: arguments, environment: environment)
        await purchases.start(now: fresh.now, testing: true, legacyTrialStart: nil)
        await fresh.start()
        let shown = await fresh.takeFirstPaywall()
        let repeated = await fresh.takeFirstPaywall()
        XCTAssertTrue(shown)
        XCTAssertFalse(repeated)
        let saved = try await store.load()
        XCTAssertEqual(saved.firstPaywallPending, false)

        try await store.save(AppData())
        let existing = DayModel(purchases: purchases, arguments: arguments, environment: environment)
        await existing.start()
        let shownToExisting = await existing.takeFirstPaywall()
        XCTAssertFalse(shownToExisting)
    }

    @MainActor
    func testSharedImportIsNotLimitedButCreationIs() async throws {
        let run = UUID().uuidString
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayCountUITests-" + run)
        defer { try? FileManager.default.removeItem(at: directory) }
        let purchases = Purchases()
        let model = DayModel(purchases: purchases, arguments: ["-ui-testing", "-store-demo"],
                             environment: ["DAYCOUNT_TEST_RUN": run])
        await purchases.start(now: model.now, testing: true, legacyTrialStart: nil)
        await model.start()
        let existing = try XCTUnwrap(model.data.events.first)
        let day = CivilDay(2026, 12, 7)
        let fifth = DateCard(title: "Fifth", kind: .countdown, day: day)
        let sixth = DateCard(title: "Sixth", kind: .countdown, day: day)
        let imported = await model.importCards([existing.card, fifth, sixth, sixth])
        XCTAssertEqual(imported, .done)
        XCTAssertEqual(model.data.events.count, 6)
        let created = await model.save(title: "Seventh", kind: .countdown, day: day, replacing: nil)
        XCTAssertTrue(created)
        let blocked = await model.save(title: "Eighth", kind: .countdown, day: day, replacing: nil)
        XCTAssertFalse(blocked, "自己新建仍按额度拦")
        let duplicate = await model.importCards([fifth])
        XCTAssertEqual(duplicate, .done)
        XCTAssertEqual(model.data.events.count, 7)
    }

    @MainActor
    func testOlderOverLimitStoreCanBeEditedAndDeleted() async throws {
        let run = UUID().uuidString
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayCountUITests-" + run)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LocalStore(directory: directory)
        let day = CivilDay(2026, 12, 7)
        let oldEvents = (1...7).map { Event(title: "Old \($0)", kind: .countdown, day: day) }
        try await store.save(AppData(events: oldEvents))
        let model = DayModel(arguments: ["-ui-testing"], environment: ["DAYCOUNT_TEST_RUN": run])
        await model.start()
        XCTAssertEqual(model.data.events, oldEvents)
        XCTAssertFalse(model.canAddEvents())
        let id = try XCTUnwrap(oldEvents.first?.id)
        XCTAssertNil(model.event(id)?.theme)
        XCTAssertNil(model.data.widgetStyle)
        let edited = await model.save(title: "Renamed", kind: .countdown, day: day, replacing: id)
        XCTAssertTrue(edited)
        XCTAssertEqual(model.event(id)?.title, "Renamed")
        for (index, event) in oldEvents.prefix(3).enumerated() {
            let deleted = await model.delete(event.id)
            XCTAssertTrue(deleted)
            XCTAssertEqual(model.canAddEvents(), index == 2)
        }
    }

    func testDateCardRoundTripUnicodeAndNormalizedDuplicates() throws {
        let now = Date()
        let card = DateCard(title: "家族出發 👨‍👩‍👧 · Café", kind: .countdown, day: CivilDay(2026, 12, 24))
        let duplicate = DateCard(title: " 家族出發 👨‍👩‍👧  ·  CAFE\u{0301} ", kind: card.kind, day: card.day)
        let second = DateCard(title: "搬進新家", kind: .elapsed, day: CivilDay(2026, 10, 1))
        XCTAssertEqual(try DateCardCodec.decodeCode(DateCardCodec.code(card)), [card])
        XCTAssertEqual(try DateCardCodec.decode(DateCardCodec.encode([card, second])), [card, second])
        let existing = Event(title: card.title, kind: card.kind, day: card.day, pin: 1, sameDay: true)
        let additions = DateCardCodec.additions([duplicate, second, second], to: [existing], at: now)
        XCTAssertEqual(additions.map(\.card), [second])
        XCTAssertNil(additions.first?.pin)
        XCTAssertEqual(additions.first?.sameDay, false)
        XCTAssertNil(additions.first?.advance)
    }

    func testDateCardRejectionAndWriteFailure() async throws {
        XCTAssertThrowsError(try DateCardCodec.decode(Data(#"{"schemaVersion":2,"cards":[]}"#.utf8))) {
            XCTAssertEqual($0 as? DateCardError, .version)
        }
        XCTAssertThrowsError(try DateCardCodec.decode(Data("not JSON".utf8)))
        XCTAssertThrowsError(try DateCardCodec.decode(Data(count: DateCardCodec.maxSize + 1))) {
            XCTAssertEqual($0 as? DateCardError, .limit)
        }
        let bad = Data(#"{"schemaVersion":1,"cards":[{"title":"Invalid","kind":"countdown","day":{"year":2026,"month":2,"day":29}}]}"#.utf8)
        XCTAssertThrowsError(try DateCardCodec.decode(bad))
        let valid = DateCard(title: "Trip", kind: .countdown, day: CivilDay(2026, 12, 24))
        XCTAssertThrowsError(try DateCardCodec.encode(Array(repeating: valid, count: DateCardCodec.maxCount + 1)))
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let bytes = Data("Existing file".utf8)
        try bytes.write(to: file)
        do {
            try await LocalStore(directory: file).save(AppData())
            XCTFail("A directory cannot replace the existing file")
        } catch {
            XCTAssertEqual(try Data(contentsOf: file), bytes)
        }
    }

    func testLargeBatchExportSplitsIntoImportableFilesInOrder() throws {
        let day = CivilDay(2026, 12, 24)
        let cards = (0...DateCardCodec.maxCount).map {
            DateCard(title: "Date \($0)", kind: .countdown, day: day)
        }
        let files = try ShareFiles.write(cards)
        let directory = try XCTUnwrap(files.first?.deletingLastPathComponent())
        defer { try? FileManager.default.removeItem(at: directory) }
        XCTAssertGreaterThan(files.count, 1)
        XCTAssertEqual(try files.flatMap { try ShareFiles.read($0) }, cards)
    }

    func testShareQRAndRenderedDimensions() async throws {
        let storeURL = ShareImage.storeURL(id: "1234567890")
        XCTAssertEqual(storeURL.absoluteString, "https://apps.apple.com/app/id1234567890")
        XCTAssertEqual(ShareImage.storeURL(id: nil).host, "example.invalid")
        let detector = try XCTUnwrap(CIDetector(ofType: CIDetectorTypeQRCode, context: CIContext(), options: [
            CIDetectorAccuracy: CIDetectorAccuracyHigh
        ]))
        let code = try XCTUnwrap(ShareImage.qr(url: storeURL))
        XCTAssertEqual((detector.features(in: CIImage(cgImage: code)).first as? CIQRCodeFeature)?.messageString, storeURL.absoluteString)
        let event = Event(title: "Exam", kind: .countdown, day: CivilDay(2026, 12, 7))
        let image = try await ShareImage.render(event: event, today: CivilDay(2026, 11, 19), url: storeURL)
        let cgImage = try XCTUnwrap(image.cgImage)
        XCTAssertEqual(cgImage.width, 1080)
        XCTAssertEqual(cgImage.height, 1440)
        let detected = detector.features(in: CIImage(cgImage: cgImage)).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        XCTAssertTrue(detected.contains(storeURL.absoluteString))
    }

    func testCoreReviewRequiresThreeActionsOnTwoLocalDates() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let firstDay = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 23)))
        let nextDay = firstDay.addingTimeInterval(2 * 3600)
        let empty = try JSONDecoder().decode(CoreReviewProgress.self, from: Data("{}".utf8))
        XCTAssertFalse(empty.isEligible)
        var progress = CoreReviewProgress.recording(empty, at: firstDay, calendar: calendar)
        var twoDays = progress
        twoDays.record(at: nextDay, calendar: calendar)
        XCTAssertFalse(twoDays.isEligible)
        progress.record(at: firstDay, calendar: calendar)
        XCTAssertFalse(progress.isEligible)

        var sameDay = progress
        sameDay.record(at: firstDay, calendar: calendar)
        XCTAssertFalse(sameDay.isEligible)

        let data = try JSONEncoder().encode(progress)
        progress = try JSONDecoder().decode(CoreReviewProgress.self, from: data)
        progress.record(at: nextDay, calendar: calendar)
        XCTAssertTrue(progress.isEligible)
    }

    func testReviewOnlyAfterThreeDaysSaveAndShare() {
        var progress = ReviewProgress()
        for day in [19, 19, 20, 21, 22] { progress.record(CivilDay(2026, 11, day)) }
        XCTAssertEqual(progress.dates.count, 3)
        progress.saved = true
        XCTAssertFalse(progress.isReady(version: "1"))
        progress.shared = true
        XCTAssertTrue(progress.isReady(version: "1"))
        progress.requestedVersion = "1"
        XCTAssertFalse(progress.isReady(version: "1"))
    }

    func testTogetherDayNumberAndNextMilestone() throws {
        let start = CivilDay(2026, 1, 1)
        XCTAssertEqual(Together.dayNumber(start: start, today: start), 1)
        XCTAssertNil(Together.dayNumber(start: start, today: CivilDay(2025, 12, 31)))
        XCTAssertNil(Together.next(start: start, today: CivilDay(2025, 12, 31)))

        let first = try XCTUnwrap(Together.next(start: start, today: start))
        XCTAssertEqual(first.kind, .hundred(100))
        XCTAssertEqual(first.day, CivilDay(2026, 4, 10))
        XCTAssertEqual(first.daysAway, 99)

        let onDay = try XCTUnwrap(Together.next(start: start, today: CivilDay(2026, 4, 10)))
        XCTAssertEqual(Together.dayNumber(start: start, today: CivilDay(2026, 4, 10)), 100)
        XCTAssertEqual(onDay.daysAway, 0)

        let late = try XCTUnwrap(Together.next(start: start, today: CivilDay(2026, 12, 20)))
        XCTAssertEqual(late.kind, .anniversary(1))
        XCTAssertEqual(late.day, CivilDay(2027, 1, 1))
        XCTAssertEqual(late.daysAway, 12)

        let leap = try XCTUnwrap(Together.next(start: CivilDay(2024, 2, 29), today: CivilDay(2025, 2, 20)))
        XCTAssertEqual(leap.kind, .anniversary(1))
        XCTAssertEqual(leap.day, CivilDay(2025, 2, 28))
    }

    func testTogetherRemindersAndOldEventsDecode() throws {
        let utc = CivilDay.utc
        let now = try XCTUnwrap(CivilDay(2026, 4, 1).date(in: utc))
        var event = Event(title: "Us", kind: .elapsed, day: CivilDay(2026, 1, 1), sameDay: true)
        XCTAssertTrue(ReminderPlan.plans(events: [event], now: now, calendar: utc).isEmpty, "plain elapsed cards never remind")
        event.together = true
        let plans = ReminderPlan.plans(events: [event], now: now, calendar: utc)
        XCTAssertEqual(plans.prefix(2).map(\.offset), [1, 0])
        XCTAssertEqual(plans[1].components.day, 10)
        XCTAssertTrue(plans[1].title.hasPrefix("Us · "))
        XCTAssertEqual(plans.count, 6, "next 3 milestones × (day before + day of)")
        XCTAssertEqual(Set(plans.map(\.id)).count, 6)
        let later = try XCTUnwrap(CivilDay(2026, 4, 11).date(in: utc))
        let days = ReminderPlan.plans(events: [event], now: later, calendar: utc).filter { $0.offset == 0 }.map { $0.components.month }
        XCTAssertEqual(days, [7, 10, 1])
        event.sameDay = false
        XCTAssertTrue(ReminderPlan.plans(events: [event], now: now, calendar: utc).isEmpty)

        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(event)) as? [String: Any])
        json.removeValue(forKey: "together")
        let old = try JSONDecoder().decode(Event.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(old.together)
    }

    func testLooseUserByBuildNumber() {
        let n = Entitlement.lastLooseBuild
        XCTAssertEqual(Entitlement.isLooseUser(originalAppVersion: "1.0"), true)        // 沙盒/TestFlight
        XCTAssertEqual(Entitlement.isLooseUser(originalAppVersion: "\(n)"), true)
        XCTAssertEqual(Entitlement.isLooseUser(originalAppVersion: "\(n + 1)"), false)
        XCTAssertNil(Entitlement.isLooseUser(originalAppVersion: nil))
    }

    func testUnavailableIsNotStoredThenNewUserResolves() {
        var e = Entitlement(firstOpen: Date())
        e.resolveLooseLimit(originalAppVersion: nil)
        XCTAssertNil(e.looseLimit)
        XCTAssertEqual(e.eventLimit, Entitlement.legacyFreeEventLimit)
        e.resolveLooseLimit(originalAppVersion: "\(Entitlement.lastLooseBuild + 1)")
        XCTAssertEqual(e.looseLimit, false)
        XCTAssertEqual(e.eventLimit, 1)
        e.resolveLooseLimit(originalAppVersion: "1.0")                   // 判出来就不再改
        XCTAssertEqual(e.looseLimit, false)
    }

    func testNewUserLimitIsOneOldUserKeepsFive() throws {
        let now = Date()
        var e = Entitlement(firstOpen: now)
        e.resolveLooseLimit(originalAppVersion: "\(Entitlement.lastLooseBuild + 1)")
        XCTAssertTrue(e.allowsAdding(1, to: 0, at: now))
        XCTAssertFalse(e.allowsAdding(1, to: 1, at: now))
        var old = Entitlement(firstOpen: now)
        old.resolveLooseLimit(originalAppVersion: "\(Entitlement.lastLooseBuild)")
        XCTAssertTrue(old.allowsAdding(1, to: 4, at: now))
        XCTAssertFalse(old.allowsAdding(1, to: 5, at: now))
        let data = try JSONEncoder().encode(old)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json.removeValue(forKey: "looseLimit")
        let decoded = try JSONDecoder().decode(Entitlement.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(decoded.looseLimit)
        XCTAssertEqual(decoded.eventLimit, 5)
    }

    func testImportedCardsDoNotUseNewUserQuota() throws {
        let now = Date()
        var e = Entitlement(firstOpen: now)
        e.resolveLooseLimit(originalAppVersion: "\(Entitlement.lastLooseBuild + 1)")
        let shared = DateCard(title: "Friend", kind: .countdown, day: CivilDay(2026, 12, 24))
        var events = DateCardCodec.additions([shared], to: [], at: now)
        XCTAssertEqual(events.first?.imported, true)
        XCTAssertTrue(e.allowsAdding(1, to: Event.ownCount(events), at: now), "先导入 1 张，还能自己建第 1 张")
        events.append(Event(title: "Mine", kind: .countdown, day: CivilDay(2026, 12, 25), createdAt: now, modifiedAt: now))
        XCTAssertFalse(e.allowsAdding(1, to: Event.ownCount(events), at: now), "自己建第 2 张要拦")
        let three = (1...3).map { DateCard(title: "Shared \($0)", kind: .countdown, day: CivilDay(2026, 12, $0)) }
        events += DateCardCodec.additions(three, to: events, at: now)
        XCTAssertEqual(events.count, 5)
        XCTAssertEqual(Event.ownCount(events), 1, "导入 3 张超过额度也照收、不计数")
    }

    func testOldEventsWithoutImportedFieldStillCount() throws {
        let mine = Event(title: "Old", kind: .countdown, day: CivilDay(2026, 1, 1))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(mine)) as? [String: Any])
        json.removeValue(forKey: "imported")
        let decoded = try JSONDecoder().decode(Event.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(decoded.imported)
        XCTAssertEqual(Event.ownCount([decoded]), 1)
    }
}

extension CoreTests {
    func testUIFixtureImportCodeDecodes() throws {
        let payload = Data(#"{"schemaVersion":1,"cards":[{"title":"Shared Date","kind":"countdown","day":{"year":2026,"month":12,"day":24}}]}"#.utf8)
        let encoded = payload.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        let cards = try DateCardCodec.decodeCode("DATECARD1." + encoded)
        XCTAssertEqual(cards.map(\.title), ["Shared Date"])
        XCTAssertEqual(try DateCardCodec.decodeCode(DateCardCodec.code(cards[0])), cards)
    }
}
