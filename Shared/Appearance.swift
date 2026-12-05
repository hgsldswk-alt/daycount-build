import SwiftUI

enum CardTheme: String, Codable, CaseIterable, Identifiable {
    case classic, teal, coral, amber, pine

    var id: String { rawValue }
    var title: String {
        switch self {
        case .classic: return L.t("theme.classic")
        case .teal: return L.t("theme.teal")
        case .coral: return L.t("theme.coral")
        case .amber: return L.t("theme.amber")
        case .pine: return L.t("theme.pine")
        }
    }

    var color: Color {
        switch self {
        case .classic: return Color(red: 32 / 255, green: 57 / 255, blue: 184 / 255)
        case .teal: return Color(red: 0.07, green: 0.38, blue: 0.34)
        case .coral: return Color(red: 0.63, green: 0.24, blue: 0.21)
        case .amber: return Color(red: 0.51, green: 0.32, blue: 0.10)
        case .pine: return Color(red: 0.08, green: 0.33, blue: 0.20)
        }
    }
}

enum DayWidgetStyle: String, Codable, CaseIterable, Identifiable {
    case classic, gradient, minimal, holiday

    var id: String { rawValue }
    var title: String {
        switch self {
        case .classic: return L.t("widget.style.classic")
        case .gradient: return L.t("widget.style.gradient")
        case .minimal: return L.t("widget.style.minimal")
        case .holiday: return L.t("widget.style.holiday")
        }
    }

    var symbol: String {
        switch self {
        case .classic: return "square.fill"
        case .gradient: return "square.lefthalf.filled"
        case .minimal: return "square"
        case .holiday: return "snowflake"
        }
    }

    var tint: Color { self == .minimal ? CardTheme.classic.color : .white }

    var background: LinearGradient {
        let blue = CardTheme.classic.color
        let colors: [Color]
        switch self {
        case .classic: colors = [blue, blue]
        case .gradient: colors = [Color(red: 0.10, green: 0.22, blue: 0.62),
                                  Color(red: 0.11, green: 0.43, blue: 0.65)]
        case .minimal: colors = [Color(red: 0.91, green: 0.94, blue: 1), .white]
        case .holiday: colors = [CardTheme.pine.color, Color(red: 0.55, green: 0.10, blue: 0.16)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
