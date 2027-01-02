import Foundation

/// The "Find a time" grid: one column per day, one row per hour, for the next week.
struct TimeGrid {
    struct Cell: Hashable {
        let day: Int
        let row: Int
    }

    static let dayCount = 7
    static let hours = Array(9..<23)

    let days: [Date]
    private let calendar: Calendar
    private let earliest: Date

    init(now: Date = Date(), calendar: Calendar = .autoupdatingCurrent) {
        self.calendar = calendar
        earliest = CrewDate.nextQuarterUTC(from: now)
        let today = calendar.startOfDay(for: now)
        days = (0..<Self.dayCount).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    /// The part of a cell still ahead of us, or nil once it has passed.
    func interval(_ cell: Cell) -> DateInterval? {
        guard let start = calendar.date(bySettingHour: Self.hours[cell.row], minute: 0, second: 0, of: days[cell.day])
        else { return nil }
        let end = start.addingTimeInterval(3600)
        let from = max(start, earliest)
        return from < end ? DateInterval(start: from, end: end) : nil
    }

    var openCells: [Cell] {
        (0..<days.count).flatMap { day in Self.hours.indices.map { Cell(day: day, row: $0) } }
            .filter { interval($0) != nil }
    }

    /// Cells whose whole remaining time falls inside one saved range.
    func cells(coveredBy ranges: [TimeIntervalDTO]) -> Set<Cell> {
        let spans = ranges.compactMap { range -> DateInterval? in
            guard let start = CrewDate.parse(range.start), let end = CrewDate.parse(range.end), end > start else { return nil }
            return DateInterval(start: start, end: end)
        }
        return Set(openCells.filter { cell in
            guard let wanted = interval(cell) else { return false }
            return spans.contains { $0.start <= wanted.start && $0.end >= wanted.end }
        })
    }

    /// Open cells with nothing on the calendar.
    func cells(freeOf busy: [DateInterval]) -> Set<Cell> {
        Set(openCells.filter { cell in
            guard let wanted = interval(cell) else { return false }
            return !busy.contains { $0.start < wanted.end && $0.end > wanted.start }
        })
    }

    /// Selected cells as the fewest ranges, joining neighbouring hours.
    func ranges(for selected: Set<Cell>) -> [TimeIntervalDTO] {
        var spans: [DateInterval] = []
        for span in selected.compactMap(interval).sorted(by: { $0.start < $1.start }) {
            if let last = spans.last, span.start <= last.end {
                spans[spans.count - 1] = DateInterval(start: last.start, end: max(last.end, span.end))
            } else {
                spans.append(span)
            }
        }
        return spans.map { TimeIntervalDTO(start: CrewDate.format($0.start), end: CrewDate.format($0.end)) }
    }

    /// Dragging paints the rectangle between where it began and where it is now.
    static func paint(_ base: Set<Cell>, from anchor: Cell, to cell: Cell, on: Bool) -> Set<Cell> {
        var result = base
        for day in min(anchor.day, cell.day)...max(anchor.day, cell.day) {
            for row in min(anchor.row, cell.row)...max(anchor.row, cell.row) {
                if on {
                    result.insert(Cell(day: day, row: row))
                } else {
                    result.remove(Cell(day: day, row: row))
                }
            }
        }
        return result
    }
}
