import SwiftUI
import WidgetKit

private struct DayEntry: TimelineEntry {
    let date: Date
    let today: CivilDay
    let card: WidgetSnapshot.Card?
    let style: DayWidgetStyle
    let locked: Bool
}

private struct DayProvider: TimelineProvider {
    var requiresPro = false

    func placeholder(in context: Context) -> DayEntry { sample(at: Date()) }

    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
        let now = Date()
        let snapshot = WidgetSnapshot.read()
        let entry = makeEntry(at: now, snapshot: snapshot)
        completion(context.isPreview && entry.card == nil && !entry.locked ? sample(at: now) : entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let calendar = CivilDay.localCalendar()
        let snapshot = WidgetSnapshot.read()
        let now = Date()
        let midnight = calendar.startOfDay(for: now)
        let days = (1...7).compactMap { calendar.date(byAdding: .day, value: $0, to: midnight) }
        let transitions = snapshot?.premiumAccess.transitionDates.filter { date in
            date > now && date <= (days.last ?? now)
        } ?? []
        let entries = Set([now] + days + transitions).sorted()
            .map { makeEntry(at: $0, snapshot: snapshot, calendar: calendar) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func makeEntry(at date: Date, snapshot: WidgetSnapshot?, calendar: Calendar = CivilDay.localCalendar()) -> DayEntry {
        let day = snapshot?.previewDay ?? CivilDay(date, in: calendar)
        let unlocked = snapshot?.premiumAccess.isUnlocked(at: date) == true
        let locked = requiresPro && !unlocked
        return DayEntry(date: date, today: day, card: locked ? nil : snapshot?.card(today: day),
                        style: snapshot?.displayStyle(at: date) ?? .classic, locked: locked)
    }

    private func sample(at date: Date) -> DayEntry {
        let today = CivilDay(date)
        let event = Event(title: L.t("demo.exam"), kind: .countdown, day: today.adding(days: 18) ?? today)
        return DayEntry(date: date, today: today, card: WidgetSnapshot.Card(event), style: .classic, locked: false)
    }
}

private struct DayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DayEntry

    var body: some View {
        WidgetFace(family: family, today: entry.today, card: entry.card, style: entry.style, locked: entry.locked)
            .containerBackground(for: .widget) {
                switch family {
                case .accessoryInline, .accessoryCircular, .accessoryRectangular: Color.clear
                default: entry.style.background
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(entry.card.map {
                L.f("widget.accessibility", $0.title, $0.reading(today: entry.today).text, $0.day.formatted(.plain))
            } ?? L.t(entry.locked ? "widget.locked" : "widget.empty"))
            .widgetURL(URL(string: link))
    }

    private var link: String {
        guard entry.locked else { return "daycount://event/" + (entry.card?.id.uuidString ?? "") }
        switch family {
        case .accessoryInline, .accessoryCircular, .accessoryRectangular: return "daycount://premium-widget/lockscreen"
        default: return "daycount://premium-widget/sizes"
        }
    }
}

@main
struct DayCountWidgetBundle: WidgetBundle {
    var body: some Widget {
        DayCountWidget()
        PremiumDayCountWidget()
    }
}

private struct DayCountWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshot.kind, provider: DayProvider()) { DayWidgetView(entry: $0) }
            .configurationDisplayName(L.t("widget.name"))
            .description(L.t("widget.description"))
            .supportedFamilies([.systemSmall])
    }
}

private struct PremiumDayCountWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshot.premiumKind, provider: DayProvider(requiresPro: true)) {
            DayWidgetView(entry: $0)
        }
        .configurationDisplayName(L.t("widget.premium-name"))
        .description(L.t("widget.premium-description"))
        .supportedFamilies([.systemMedium, .systemLarge, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}
