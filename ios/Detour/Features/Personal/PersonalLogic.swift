import Foundation

enum PersonalLogic {
    static let categories = ["outdoors", "culture", "creative", "food", "social", "sports"]
    static let windows = [15, 30, 60, 120]
    static let budgets = [0, 1000, 1500, 2500, 5000, 10000]

    static func filter(_ quests: [Quest], category: String?) -> [Quest] {
        guard let category, !category.isEmpty else { return quests }
        return quests.filter { $0.category == category }
    }

    /// Calendar-aware window. `nil` free minutes means manual profile time; `0` means busy now.
    /// Busy doesn't hide anything: you may still want to pick one for later.
    static func effectiveWindow(profileMinutes: Int, freeNowMinutes: Int?) -> Int {
        guard let free = freeNowMinutes, free > 0 else { return profileMinutes }
        return min(profileMinutes, free)
    }

    static func fits(_ quest: Quest, profile: Profile, freeNowMinutes: Int?) -> Bool {
        quest.totalMinutes <= effectiveWindow(profileMinutes: profile.minutes, freeNowMinutes: freeNowMinutes)
    }

    /// Preserves incoming rank. A true 15-minute portable task fits a 15-minute window.
    static func fitting(_ quests: [Quest], profile: Profile, freeNowMinutes: Int?) -> [Quest] {
        quests.filter { fits($0, profile: profile, freeNowMinutes: freeNowMinutes) }
    }

    static func isExpired(_ session: QuestSession, now: Date = Date()) -> Bool {
        guard let end = WireDate.parse(session.expiresAt) else { return true }
        return now >= end
    }

    static func memories(inMonth month: String, from memories: [Memory], timeZone: TimeZone = .current) -> [Memory] {
        memories.filter { memory in
            guard let date = WireDate.parse(memory.completedAt) else { return false }
            return localMonth(date, timeZone: timeZone) == month
        }
    }

    /// The month it was on the phone's clock.
    static func localMonth(_ date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month], from: date)
        let year = parts.year ?? 0
        let month = parts.month ?? 0
        return String(format: "%04d-%02d", year, month)
    }

    static func budgetChoices(including current: Int) -> [Int] {
        var values = Set(budgets)
        values.insert(min(max(current, 0), 10000))
        return values.sorted()
    }
}
