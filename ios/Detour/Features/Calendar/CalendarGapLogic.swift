import Foundation

enum CalendarEventAvailability: Equatable, Sendable {
    case busy
    case tentative
    case free
    case unavailable
    case unknown
}

enum CalendarEventStatus: Equatable, Sendable {
    case none
    case confirmed
    case tentative
    case canceled
}

struct CalendarEventSnapshot: Equatable, Sendable {
    var start: Date
    var end: Date
    var isAllDay: Bool
    var availability: CalendarEventAvailability
    var status: CalendarEventStatus
    var userDeclined: Bool
}

struct CalendarGapResult: Equatable, Sendable {
    /// Whole minutes remaining in the current free stretch. `0` means busy now.
    var freeNowMinutes: Int
    /// Next future free stretch of at least 15 minutes, if one exists in the window.
    var nextFree: DateInterval?
}

enum CalendarGapLogic {
    static let windowDuration: TimeInterval = 24 * 3600
    static let minimumNextFree: TimeInterval = 15 * 60

    static func window(from now: Date) -> DateInterval {
        DateInterval(start: now, duration: windowDuration)
    }

    static func isBusy(_ event: CalendarEventSnapshot) -> Bool {
        if event.status == .canceled { return false }
        if event.userDeclined { return false }
        switch event.availability {
        case .free:
            return false
        case .busy, .tentative, .unavailable, .unknown:
            return event.end > event.start
        }
    }

    static func busySpans(
        from events: [CalendarEventSnapshot],
        window: DateInterval
    ) -> [DateInterval] {
        let clipped = events.compactMap { event -> DateInterval? in
            guard isBusy(event) else { return nil }
            return clip(start: event.start, end: event.end, to: window)
        }
        return merge(clipped)
    }

    static func merge(_ spans: [DateInterval]) -> [DateInterval] {
        let sorted = spans
            .filter { $0.duration > 0 }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                return lhs.end < rhs.end
            }
        guard var current = sorted.first else { return [] }
        var merged: [DateInterval] = []
        for span in sorted.dropFirst() {
            if span.start <= current.end {
                let end = max(current.end, span.end)
                current = DateInterval(start: current.start, end: end)
            } else {
                merged.append(current)
                current = span
            }
        }
        merged.append(current)
        return merged
    }

    static func availability(
        now: Date,
        events: [CalendarEventSnapshot],
        windowEnd: Date? = nil
    ) -> CalendarGapResult {
        let end = windowEnd ?? now.addingTimeInterval(windowDuration)
        let window = DateInterval(start: now, end: max(end, now))
        let busy = busySpans(from: events, window: window)
        return availability(now: now, busy: busy, windowEnd: window.end)
    }

    static func availability(
        now: Date,
        busy: [DateInterval],
        windowEnd: Date
    ) -> CalendarGapResult {
        let merged = merge(busy.compactMap { clip(start: $0.start, end: $0.end, to: DateInterval(start: now, end: max(windowEnd, now))) })
        let currentBusy = merged.first { $0.start <= now && now < $0.end }

        let freeNowMinutes: Int
        if currentBusy != nil {
            freeNowMinutes = 0
        } else {
            let nextBusyStart = merged.first { $0.start > now }?.start ?? windowEnd
            freeNowMinutes = wholeMinutes(from: now, to: nextBusyStart)
        }

        let searchStart: Date
        if let currentBusy {
            searchStart = currentBusy.end
        } else if let nextBusy = merged.first(where: { $0.start > now }) {
            searchStart = nextBusy.end
        } else {
            return CalendarGapResult(freeNowMinutes: freeNowMinutes, nextFree: nil)
        }

        return CalendarGapResult(
            freeNowMinutes: freeNowMinutes,
            nextFree: nextGap(after: searchStart, busy: merged, windowEnd: windowEnd)
        )
    }

    static func wholeMinutes(from start: Date, to end: Date) -> Int {
        max(0, Int(end.timeIntervalSince(start) / 60.0))
    }

    private static func nextGap(
        after start: Date,
        busy: [DateInterval],
        windowEnd: Date
    ) -> DateInterval? {
        var cursor = start
        while cursor < windowEnd {
            if let blocking = busy.first(where: { $0.start <= cursor && cursor < $0.end }) {
                cursor = blocking.end
                continue
            }
            let gapEnd = busy.first(where: { $0.start > cursor })?.start ?? windowEnd
            if gapEnd.timeIntervalSince(cursor) >= minimumNextFree {
                return DateInterval(start: cursor, end: gapEnd)
            }
            cursor = gapEnd
            if let blocking = busy.first(where: { $0.start <= cursor && cursor < $0.end }) {
                cursor = blocking.end
            } else if gapEnd >= windowEnd {
                return nil
            }
        }
        return nil
    }

    private static func clip(start: Date, end: Date, to window: DateInterval) -> DateInterval? {
        let clippedStart = max(start, window.start)
        let clippedEnd = min(end, window.end)
        guard clippedEnd > clippedStart else { return nil }
        return DateInterval(start: clippedStart, end: clippedEnd)
    }
}
