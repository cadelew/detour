import Foundation

enum CrewDate {
    static let allowedDurations = [30, 60, 90, 120]
    static let horizonHours = 168
    static let maxIntervals = 28

    static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    static func displayCalendar(
        timeZone: TimeZone = .autoupdatingCurrent,
        locale: Locale = .autoupdatingCurrent
    ) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = locale
        return calendar
    }

    static func parse(_ value: String) -> Date? {
        WireDate.parse(value)
    }

    static func format(_ date: Date) -> String {
        WireDate.format(date)
    }

    /// True when `date` lands on a UTC quarter hour with zero seconds and milliseconds.
    static func isUTCQuarterHour(_ date: Date) -> Bool {
        let comps = utcCalendar.dateComponents(
            [.minute, .second, .nanosecond],
            from: date
        )
        let minute = comps.minute ?? -1
        let second = comps.second ?? -1
        let nanosecond = comps.nanosecond ?? -1
        return minute % 15 == 0 && second == 0 && nanosecond == 0
    }

    /// Next UTC quarter hour. Inclusive when `now` is already aligned.
    static func nextQuarterUTC(from now: Date) -> Date {
        if isUTCQuarterHour(now) {
            return stripSubseconds(now)
        }
        return roundUpToUTCQuarter(now)
    }

    static func roundUpToUTCQuarter(_ date: Date) -> Date {
        if isUTCQuarterHour(date) {
            return stripSubseconds(date)
        }
        let calendar = utcCalendar
        var comps = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: date
        )
        let minute = comps.minute ?? 0
        let snapped = ((minute / 15) + 1) * 15
        if snapped == 60 {
            comps.minute = 0
            guard let hourStart = calendar.date(from: comps),
                  let nextHour = calendar.date(byAdding: .hour, value: 1, to: hourStart)
            else {
                return date
            }
            return nextHour
        }
        comps.minute = snapped
        comps.second = 0
        comps.nanosecond = 0
        return calendar.date(from: comps) ?? date
    }

    static func roundDownToUTCQuarter(_ date: Date) -> Date {
        let calendar = utcCalendar
        var comps = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: date
        )
        let minute = comps.minute ?? 0
        comps.minute = (minute / 15) * 15
        comps.second = 0
        comps.nanosecond = 0
        return calendar.date(from: comps) ?? date
    }

    static func horizonEnd(from now: Date) -> Date {
        now.addingTimeInterval(TimeInterval(horizonHours * 3600))
    }

    static func stripSubseconds(_ date: Date) -> Date {
        let calendar = utcCalendar
        var comps = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: date
        )
        comps.nanosecond = 0
        return calendar.date(from: comps) ?? date
    }

    static func displayDateTime(
        _ value: String,
        timeZone: TimeZone = .autoupdatingCurrent,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        guard let date = parse(value) else { return value }
        return displayDateTime(date, timeZone: timeZone, locale: locale)
    }

    static func displayDateTime(
        _ date: Date,
        timeZone: TimeZone = .autoupdatingCurrent,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let formatter = DateFormatter()
        formatter.calendar = displayCalendar(timeZone: timeZone, locale: locale)
        formatter.timeZone = timeZone
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("EEE MMM d jmm")
        return formatter.string(from: date)
    }

    static func displayTime(
        _ date: Date,
        timeZone: TimeZone = .autoupdatingCurrent,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let formatter = DateFormatter()
        formatter.calendar = displayCalendar(timeZone: timeZone, locale: locale)
        formatter.timeZone = timeZone
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("jmm")
        return formatter.string(from: date)
    }

    static func displayDay(
        _ date: Date,
        timeZone: TimeZone = .autoupdatingCurrent,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let formatter = DateFormatter()
        formatter.calendar = displayCalendar(timeZone: timeZone, locale: locale)
        formatter.timeZone = timeZone
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("EEEE MMM d")
        return formatter.string(from: date)
    }

    static func displayRange(
        start: String,
        end: String,
        timeZone: TimeZone = .autoupdatingCurrent,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        guard let startDate = parse(start), let endDate = parse(end) else {
            return "\(start) – \(end)"
        }
        let calendar = displayCalendar(timeZone: timeZone, locale: locale)
        if calendar.isDate(startDate, inSameDayAs: endDate) {
            return "\(displayDay(startDate, timeZone: timeZone, locale: locale)) · \(displayTime(startDate, timeZone: timeZone, locale: locale)) – \(displayTime(endDate, timeZone: timeZone, locale: locale))"
        }
        return "\(displayDateTime(startDate, timeZone: timeZone, locale: locale)) – \(displayDateTime(endDate, timeZone: timeZone, locale: locale))"
    }

    static func isExpired(_ value: String, now: Date) -> Bool {
        guard let date = parse(value) else { return true }
        return date <= now
    }

    static func minutesBetween(start: String, end: String) -> Int? {
        guard let startDate = parse(start), let endDate = parse(end) else { return nil }
        return Int(endDate.timeIntervalSince(startDate) / 60)
    }
}
