import SwiftUI

extension Color {
    static let streakFlame = Color(denHex: 0xF2803A)
}

/// Seven day circles ending today: a flame for a detour, a snowflake for a freeze.
struct StreakWeekRow: View {
    var today: String
    var kinds: [String: StreakStatus.Day.Kind]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(StreakLogic.week(endingOn: today), id: \.self) { day in
                let kind = kinds[day]
                VStack(spacing: 4) {
                    Text(Self.letter(day))
                        .font(Theme.body(.caption).weight(.bold))
                        .foregroundStyle(day == today ? Theme.ink : Theme.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Circle()
                        .fill(kind == .quest ? Color.streakFlame : kind == .freeze ? Theme.sky : Theme.ink.opacity(0.08))
                        .aspectRatio(1, contentMode: .fit)
                        .frame(maxWidth: 40)
                        .overlay {
                            if let kind {
                                Image(systemName: kind == .quest ? "flame.fill" : "snowflake")
                                    .foregroundStyle(kind == .quest ? .white : Theme.ink)
                                    .font(.subheadline.weight(.bold))
                            }
                        }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Self.label(day, kind: kind))
            }
        }
    }

    private static func letter(_ day: String) -> String {
        guard let date = StreakLogic.date(day) else { return "" }
        let index = StreakLogic.calendar.component(.weekday, from: date) - 1
        return Calendar.current.veryShortStandaloneWeekdaySymbols[index]
    }

    static func label(_ day: String, kind: StreakStatus.Day.Kind?) -> String {
        guard let date = StreakLogic.date(day) else { return day }
        var style = Date.FormatStyle.dateTime.weekday(.wide).month(.wide).day()
        style.timeZone = StreakLogic.calendar.timeZone
        let state = kind == .quest ? "detour" : kind == .freeze ? "freeze" : "empty"
        return "\(date.formatted(style)), \(state)"
    }
}

/// The payoff for the first detour of the day. The completion screen drives its steps.
struct StreakCelebrationCard: View {
    var gain: StreakGain
    var today: String
    var days: [StreakStatus.Day]
    var shownCount: Int
    var popped: Bool
    var coinParty: Int

    @ScaledMetric(relativeTo: .largeTitle) private var flameSize: CGFloat = 56

    /// Today fills as the flame lands, whether or not the refreshed streak has arrived.
    private var kinds: [String: StreakStatus.Day.Kind] {
        var kinds = StreakLogic.kinds(days)
        kinds[today] = popped ? .quest : nil
        return kinds
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "flame.fill")
                    .font(.system(size: flameSize))
                    .foregroundStyle(Color.streakFlame)
                    .scaleEffect(popped ? 1 : 0.2)
                    .opacity(popped ? 1 : 0)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(shownCount)")
                        .font(Theme.title(.largeTitle))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("day streak")
                        .font(Theme.title(.headline))
                }
                .foregroundStyle(Theme.ink)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(gain.current) day streak")
            }
            StreakWeekRow(today: today, kinds: kinds)
            if gain.milestoneCoins > 0 {
                CoinLabel(amount: gain.milestoneCoins, prefix: "+")
                    .font(Theme.title(.title2))
            }
            if gain.freezeEarned {
                Label("+1 freeze", systemImage: "snowflake")
                    .font(Theme.title(.subheadline))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Theme.sky, in: Capsule())
            }
        }
        .frame(maxWidth: .infinity)
        .paperCard()
        .overlay { ConfettiBurst(trigger: coinParty).frame(width: 600, height: 600) }
        .accessibilityIdentifier("streak-celebration")
    }
}
