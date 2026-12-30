import Foundation

enum PersonalFormatting {
    static func minutesLabel(_ minutes: Int) -> String {
        minutes == 1 ? "1 minute" : "\(minutes) minutes"
    }

    static func compactMinutes(_ minutes: Int) -> String {
        "\(minutes) min"
    }

    static func windowCopy(_ minutes: Int) -> String {
        "You have \(minutes) minutes."
    }

    static func distance(_ meters: Int) -> String {
        let miles = Double(meters) / 1609.344
        if miles < 0.1 {
            return "\(meters) m"
        }
        return String(format: "%.1f mi", miles)
    }

    static func distanceLabel(_ meters: Int?) -> String? {
        guard let meters else { return nil }
        return distance(meters)
    }

    static func cost(_ cents: Int) -> String {
        if cents <= 0 { return "Free" }
        if cents % 100 == 0 {
            return "$\(cents / 100)"
        }
        return String(format: "$%.2f", Double(cents) / 100)
    }

    static func xp(_ value: Int) -> String {
        "\(value) XP"
    }

    static func plusXP(_ value: Int) -> String {
        "+\(value) XP"
    }

    static func party(min: Int, max: Int) -> String {
        if min == 1 && max == 1 { return "Solo" }
        if min == max { return "\(min) people" }
        return "\(min)–\(max) people"
    }

    static func category(_ raw: String) -> String {
        raw.replacingOccurrences(of: "_", with: " ").capitalized
    }

    static func clock(_ iso: String) -> String {
        guard let date = WireDate.parse(iso) else { return "Unknown time" }
        let formatter = DateFormatter()
        formatter.timeZone = .autoupdatingCurrent
        formatter.locale = .autoupdatingCurrent
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    static func day(_ iso: String) -> String {
        guard let date = WireDate.parse(iso) else { return "Unknown date" }
        let formatter = DateFormatter()
        formatter.timeZone = .autoupdatingCurrent
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("EEEE, MMM d")
        return formatter.string(from: date)
    }

    static func intervalDay(_ interval: DateInterval) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = .autoupdatingCurrent
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("EEEE, MMM d")
        return formatter.string(from: interval.start)
    }

    static func intervalClock(_ interval: DateInterval) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = .autoupdatingCurrent
        formatter.locale = .autoupdatingCurrent
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return "\(formatter.string(from: interval.start))–\(formatter.string(from: interval.end))"
    }

    static func monthTitle(_ yyyyMM: String) -> String {
        let parts = yyyyMM.split(separator: "-")
        guard parts.count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              (1...12).contains(month) else {
            return yyyyMM
        }
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = 1
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        guard let date = calendar.date(from: components) else { return yyyyMM }
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        return formatter.string(from: date)
    }

    static func utcMonthTitle(_ yyyyMM: String) -> String {
        "\(monthTitle(yyyyMM)) · UTC"
    }

    static func remaining(until iso: String, now: Date = Date()) -> String {
        guard let end = WireDate.parse(iso) else { return "Deadline unknown" }
        let seconds = Int(end.timeIntervalSince(now))
        if seconds <= 0 { return "Window closed" }
        let minutes = seconds / 60
        if minutes < 1 { return "Less than a minute left" }
        if minutes == 1 { return "1 minute left" }
        if minutes < 60 { return "\(minutes) minutes left" }
        let hours = minutes / 60
        let rest = minutes % 60
        if rest == 0 {
            return hours == 1 ? "1 hour left" : "\(hours) hours left"
        }
        return "\(hours)h \(rest)m left"
    }

    static func questMeta(_ quest: Quest) -> [String] {
        var items = [
            compactMinutes(quest.totalMinutes),
            cost(quest.costCents)
        ]
        if let distance = distanceLabel(quest.distanceM) {
            items.insert(distance, at: 1)
        }
        if quest.stepFree {
            items.append("Step-free")
        }
        return items
    }
}
