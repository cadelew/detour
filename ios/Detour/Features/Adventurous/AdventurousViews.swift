import SwiftUI

/// The pure parts of the weekly race.
enum AdventurousBoard {
    /// Whole days, then hours, then minutes, rounded down but never to zero.
    static func timeLeft(until end: Date, now: Date) -> String {
        let seconds = Int(end.timeIntervalSince(now))
        if seconds <= 0 { return "Ending now" }
        if seconds >= 86_400 { return "\(seconds / 86_400)d left" }
        if seconds >= 3_600 { return "\(seconds / 3_600)h left" }
        return "\(max(1, seconds / 60))m left"
    }

    /// The first five, and you after them if you are further down.
    static func shown(_ standings: [AdventurousRace.Standing]) -> [AdventurousRace.Standing] {
        var rows = Array(standings.prefix(5))
        if !rows.contains(where: \.you), let you = standings.first(where: \.you) { rows.append(you) }
        return rows
    }

    /// How far along the track a score gets, from 0 to 1. The leader reaches the end.
    static func progress(_ score: Int, best: Int) -> Double {
        best > 0 ? min(1, max(0, Double(score) / Double(best))) : 0
    }
}

/// Last week's winner.
struct ChampionRibbon: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "rosette")
                .accessibilityHidden(true)
            Text("Most adventurous")
                .lineLimit(1)
        }
        .font(Theme.body(.caption2).weight(.heavy))
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Theme.sun, in: Capsule())
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// This week's race between you and your friends. Loads itself, and draws nothing
/// until it has or if you have no friends.
struct AdventurousCard: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openTab) private var openTab
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var race: AdventurousRace?
    @State private var loadedFor = ""
    /// False until the aliens have left the start line.
    @State private var arrived = false

    var body: some View {
        VStack(spacing: 0) {
            if let race, loadedFor == app.userId, race.standings.contains(where: { !$0.you }) {
                card(race)
            } else {
                Color.clear.frame(height: 0)
            }
        }
        .task(id: "\(app.userId)-\(app.revision)") { await load() }
    }

    private func load() async {
        let user = app.userId
        // Keep the last race when a refresh fails.
        guard let loaded = try? await AdventurousAPI.load(app.api), user == app.userId else { return }
        race = loaded
        loadedFor = user
    }

    private func card(_ race: AdventurousRace) -> some View {
        let rows = AdventurousBoard.shown(race.standings)
        let best = race.standings.map(\.score).max() ?? 0
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Most adventurous")
                    .font(Theme.title(.title3))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if let ends = race.ends {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        Text(AdventurousBoard.timeLeft(until: ends, now: context.date))
                            .font(Theme.body(.subheadline).weight(.bold))
                            .foregroundStyle(Theme.plum)
                    }
                }
            }
            VStack(spacing: 6) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, standing in
                    lane(standing, champion: race.champions.contains(standing.id), progress: AdventurousBoard.progress(standing.score, best: best))
                        .animation(reduceMotion ? nil : .spring(duration: 0.6, bounce: 0.25).delay(Double(index) * 0.06), value: arrived)
                        .animation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.2), value: standing.score)
                }
            }
            if best == 0 {
                Button("Find a quest") { openTab(.explore) }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .paperCard()
        .entrance()
        .onAppear { arrived = true }
    }

    private func lane(_ standing: AdventurousRace.Standing, champion: Bool, progress: Double) -> some View {
        let name = standing.you ? "You" : "@\(standing.handle)"
        // Reduced motion starts everyone where they belong.
        let along = arrived || reduceMotion ? progress : 0
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(name)
                    .font(Theme.body(.subheadline).weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                if champion { ChampionRibbon() }
                Spacer(minLength: 4)
                CountingText(value: standing.score)
                    .font(Theme.title(.headline))
                    .foregroundStyle(Theme.plum)
            }
            GeometryReader { geo in
                let width: CGFloat = 38
                let x = (geo.size.width - width) * along
                ZStack(alignment: .bottomLeading) {
                    Capsule()
                        .fill(Theme.ink.opacity(0.1))
                        .frame(height: 8)
                    Capsule()
                        .fill(Theme.plum)
                        .frame(width: progress > 0 ? x + width / 2 : 0, height: 8)
                    AlienView(companion: standing.alien)
                        .frame(width: width, height: 40, alignment: .bottom)
                        .offset(x: x, y: -6)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .bottomLeading)
            }
            .frame(height: 48)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(standing.you ? Theme.lime.opacity(0.4) : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(champion ? "\(name), last week's most adventurous" : name)
        .accessibilityValue("Score \(standing.score)")
    }
}
