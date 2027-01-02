import Foundation

/// Calendar math on the server's "YYYY-MM-DD" days. Done in UTC, so a string never shifts by a day.
enum StreakLogic {
    static let loadedDays = 120
    static let milestones: [StreakStatus.Milestone] = [
        (3, 20), (7, 50), (14, 80), (30, 150), (50, 200), (100, 400), (200, 500), (365, 1000),
    ].map { StreakStatus.Milestone(days: $0.0, coins: $0.1) }

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    static func date(_ day: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func string(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// The day it is on the phone's clock right now.
    static func localDay(_ now: Date = .now, timeZone: TimeZone = .current) -> String {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = timeZone
        let parts = local.dateComponents([.year, .month, .day], from: now)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func day(_ day: String, adding count: Int) -> String? {
        guard let date = date(day), let moved = calendar.date(byAdding: .day, value: count, to: date) else { return nil }
        return string(moved)
    }

    /// Seven days, oldest first, ending on `today`.
    static func week(endingOn today: String) -> [String] {
        (-6...0).compactMap { day(today, adding: $0) }
    }

    /// The first of the month `offset` months away from the one `today` is in.
    static func month(of today: String, offset: Int) -> Date? {
        guard let date = date(today),
              let first = calendar.date(from: calendar.dateComponents([.year, .month], from: date)) else { return nil }
        return calendar.date(byAdding: .month, value: offset, to: first)
    }

    /// A month as rows of seven: blanks until the 1st falls in its weekday column, then its days.
    static func monthGrid(of today: String, offset: Int, firstWeekday: Int) -> [String?] {
        guard let first = month(of: today, offset: offset),
              let count = calendar.range(of: .day, in: .month, for: first)?.count else { return [] }
        let blanks = (calendar.component(.weekday, from: first) - firstWeekday + 7) % 7
        let start = string(first)
        return Array(repeating: nil, count: blanks) + (0..<count).map { day(start, adding: $0) }
    }

    /// Whether the month before the shown one still has loaded days in it.
    static func canGoBack(from today: String, offset: Int) -> Bool {
        guard let shown = month(of: today, offset: offset),
              let oldest = day(today, adding: -(loadedDays - 1)).flatMap(date) else { return false }
        return shown > oldest
    }

    static func nextMilestone(after current: Int) -> StreakStatus.Milestone? {
        milestones.first { $0.days > current }
    }

    /// How full the "7 / 14 days" bar is, from 0 to 1.
    static func progress(current: Int) -> Double {
        guard let next = nextMilestone(after: current) else { return 1 }
        return Double(max(0, current)) / Double(next.days)
    }

    static func kinds(_ days: [StreakStatus.Day]) -> [String: StreakStatus.Day.Kind] {
        Dictionary(days.map { ($0.day, $0.kind) }, uniquingKeysWith: { _, last in last })
    }
}
