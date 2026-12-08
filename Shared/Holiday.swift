import Foundation

enum Holiday: String, CaseIterable, Identifiable {
    case christmas, newYear, lunarNewYear, valentines, easter, halloween

    var id: String { rawValue }

    struct Context: Equatable {
        var region: String
        var language: String

        static var current: Context {
            Context(region: Locale.current.region?.identifier ?? "",
                    language: Locale.current.language.languageCode?.identifier ?? "")
        }
    }

    static func presets(for context: Context = .current) -> [Holiday] {
        allCases.filter { $0 != .lunarNewYear || ["zh", "ko"].contains(context.language) }
    }

    func title(for context: Context = .current) -> String {
        if self == .valentines, context.region == "BR" { return L.t("holiday.valentines.br") }
        return L.t("holiday." + rawValue)
    }

    func next(onOrAfter today: CivilDay, context: Context = .current) -> CivilDay {
        let thisYear = day(in: today.year, context: context)
        return thisYear >= today ? thisYear : day(in: today.year + 1, context: context)
    }

    func day(in year: Int, context: Context = .current) -> CivilDay {
        switch self {
        case .christmas: return CivilDay(year, 12, 25)
        case .newYear: return CivilDay(year, 1, 1)
        case .valentines: return context.region == "BR" ? CivilDay(year, 6, 12) : CivilDay(year, 2, 14)
        case .halloween: return CivilDay(year, 10, 31)
        case .easter: return Self.westernEaster(year)
        case .lunarNewYear: return Self.lunarNewYear(year)
        }
    }

    static func westernEaster(_ year: Int) -> CivilDay {
        let a = year % 19, b = year / 100, c = year % 100
        let d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31
        let day = (h + l - 7 * m + 114) % 31 + 1
        return CivilDay(year, month, day)
    }

    static func lunarNewYear(_ year: Int) -> CivilDay {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        var chinese = Calendar(identifier: .chinese)
        chinese.timeZone = gregorian.timeZone
        var date = gregorian.date(from: DateComponents(year: year, month: 1, day: 21, hour: 12))!
        for _ in 0..<31 {
            let parts = chinese.dateComponents([.month, .day, .isLeapMonth], from: date)
            if parts.month == 1, parts.day == 1, parts.isLeapMonth != true { return CivilDay(date, in: gregorian) }
            date = gregorian.date(byAdding: .day, value: 1, to: date)!
        }
        return CivilDay(year, 2, 1)
    }
}
