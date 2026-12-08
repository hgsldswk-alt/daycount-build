import SwiftUI
import WidgetKit

struct WidgetFace: View {
    let family: WidgetFamily
    let today: CivilDay
    let card: WidgetSnapshot.Card?
    let style: DayWidgetStyle
    let locked: Bool

    var body: some View {
        Group {
            if family == .accessoryInline { inline }
            else if family == .accessoryCircular { circular }
            else if family == .accessoryRectangular { rectangular }
            else { home }
        }
    }

    private var home: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let card = card {
                let reading = card.reading(today: today)
                HStack {
                    Text(card.title).font(family == .systemLarge ? .title2.bold() : .subheadline.weight(.semibold)).lineLimit(2)
                    Spacer(minLength: 0)
                    if style == .gradient || family == .systemLarge {
                        Image(systemName: "calendar").font(family == .systemLarge ? .title : .subheadline)
                    }
                }
                Spacer(minLength: 2)
                if reading.state == .today {
                    Text(reading.text).font(.headline)
                } else {
                    Text(reading.prefix).font(.caption.weight(style == .minimal ? .regular : .semibold)).opacity(0.9)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(reading.days.formatted())
                            .font(.system(size: family == .systemLarge ? 80 : 46, weight: .bold, design: .rounded))
                            .monospacedDigit().widgetAccentable()
                            .lineLimit(1).minimumScaleFactor(0.35)
                        Text(reading.unit).font(.caption.weight(.medium)).lineLimit(2)
                    }
                }
                Text(card.day.formatted(.short)).font(.caption).opacity(0.9)
            } else {
                Image(systemName: locked ? "lock.fill" : "calendar").font(.title)
                Spacer()
                Text(L.t(locked ? "widget.locked" : "widget.empty")).font(.subheadline.weight(.semibold))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(style.tint)
    }

    private var inline: some View {
        Group {
            if let card = card {
                Text(card.title + " · " + card.reading(today: today).text)
            } else {
                Label(L.t(locked ? "widget.locked" : "widget.name"),
                      systemImage: locked ? "lock.fill" : "calendar")
            }
        }
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let card = card {
                let reading = card.reading(today: today)
                VStack(spacing: 0) {
                    Text(reading.days.formatted()).font(.system(.headline, design: .rounded)).widgetAccentable()
                    Text(reading.unit).font(.system(size: 8, weight: .medium))
                }
                .lineLimit(1).minimumScaleFactor(0.5).padding(4)
            } else {
                Image(systemName: locked ? "lock.fill" : "calendar")
            }
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let card = card {
                Text(card.title).font(.headline).lineLimit(1)
                Text(card.reading(today: today).text).font(.caption).widgetAccentable()
            } else {
                Label(L.t(locked ? "widget.locked" : "widget.name"),
                      systemImage: locked ? "lock.fill" : "calendar")
                    .font(.caption.weight(.semibold))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
