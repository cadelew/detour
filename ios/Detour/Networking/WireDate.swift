import Foundation

enum WireDate {
    private static let lock = NSLock()
    private static let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    static func parse(_ value: String) -> Date? {
        lock.lock()
        defer { lock.unlock() }
        return formatter.date(from: value)
    }

    static func format(_ date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        return formatter.string(from: date)
    }
}

/// User-facing timestamps use the device locale and the current auto-updating zone. Wire instants stay UTC.
enum DeviceTime {
    static var timeZone: TimeZone { .autoupdatingCurrent }

    static func displayDateTime(_ wire: String) -> String {
        guard let date = WireDate.parse(wire) else { return wire }
        return displayDateTime(date)
    }

    static func displayDateTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.timeZone = timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    static func displayTime(_ wire: String) -> String {
        guard let date = WireDate.parse(wire) else { return wire }
        return displayTime(date)
    }

    static func displayTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.timeZone = timeZone
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

/// Compatibility alias for existing call sites. Display now follows the device zone.
enum BerkeleyTime {
    static var timeZone: TimeZone { DeviceTime.timeZone }

    static func displayDateTime(_ wire: String) -> String {
        DeviceTime.displayDateTime(wire)
    }

    static func displayTime(_ wire: String) -> String {
        DeviceTime.displayTime(wire)
    }
}
