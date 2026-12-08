import Foundation

struct TogetherMilestone: Equatable {
    enum Kind: Equatable { case hundred(Int), anniversary(Int) }
    let kind: Kind
    let day: CivilDay
    let daysAway: Int

    var label: String {
        switch kind {
        case .hundred(let number): return L.f("together.day", number)
        case .anniversary(let years): return L.f(years == 1 ? "together.year.one" : "together.year", years)
        }
    }

    var text: String {
        if daysAway == 0 { return L.f("together.today", label) }
        return L.f(daysAway == 1 ? "together.next.one" : "together.next", label, daysAway)
    }
}

enum Together {
    static func dayNumber(start: CivilDay, today: CivilDay) -> Int? {
        let difference = start.distance(to: today)
        return difference >= 0 ? difference + 1 : nil
    }

    static func anniversary(_ start: CivilDay, years: Int) -> CivilDay? {
        let year = start.year + years
        guard years > 0, year <= 9999 else { return nil }
        let day = CivilDay(year, start.month, min(start.day, CivilDay(year, start.month, 1).daysInMonth))
        return day.isValid ? day : nil
    }

    static func next(start: CivilDay, today: CivilDay) -> TogetherMilestone? {
        guard let number = dayNumber(start: start, today: today) else { return nil }
        var options: [TogetherMilestone] = []
        let hundred = (number + 99) / 100 * 100
        if let day = start.adding(days: hundred - 1) {
            options.append(TogetherMilestone(kind: .hundred(hundred), day: day, daysAway: today.distance(to: day)))
        }
        var years = max(1, today.year - start.year)
        while let day = anniversary(start, years: years), day < today { years += 1 }
        if let day = anniversary(start, years: years) {
            options.append(TogetherMilestone(kind: .anniversary(years), day: day, daysAway: today.distance(to: day)))
        }
        return options.min { $0.day == $1.day ? $1.isHundred : $0.day < $1.day }
    }
}

extension Together {
    static func upcoming(start: CivilDay, today: CivilDay, count: Int) -> [TogetherMilestone] {
        var result: [TogetherMilestone] = []
        var cursor = today
        while result.count < count, let milestone = next(start: start, today: cursor) {
            result.append(TogetherMilestone(kind: milestone.kind, day: milestone.day, daysAway: today.distance(to: milestone.day)))
            guard let after = milestone.day.adding(days: 1) else { break }
            cursor = after
        }
        return result
    }
}

private extension TogetherMilestone {
    var isHundred: Bool { if case .hundred = kind { return true } else { return false } }
}
