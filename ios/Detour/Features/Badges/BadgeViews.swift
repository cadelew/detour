import SwiftUI

/// A round medal that fills its frame: the category's keepsake, a signpost with the number of quests,
/// or a pin with the number of places.
/// Until it is earned it is only a soft silhouette.
struct BadgeMedal: View {
    let badge: Badge

    var body: some View {
        let wall: Color
        switch badge.kind {
        case "quests": wall = Theme.sky
        case "places": wall = Theme.sage
        default: wall = CategoryScene(category: badge.id).wall
        }
        return GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let disc = side * 0.94
            ZStack {
                Circle()
                    .fill(badge.earned ? Theme.ledgeColor(under: wall) : Theme.ink.opacity(0.14))
                    .frame(width: disc, height: disc)
                    .offset(y: side * 0.03)
                ZStack {
                    Circle().fill(.white)
                    Circle().fill(badge.earned ? wall : Theme.ink.opacity(0.07))
                    if badge.kind == "quests" {
                        Signpost(number: badge.need, earned: badge.earned)
                    } else if badge.kind == "places" {
                        PlacePin(number: badge.need, earned: badge.earned)
                    } else if badge.earned {
                        KeepsakeArt(keepsake: CategoryScene(category: badge.id).keepsake)
                    } else {
                        Theme.ink.opacity(0.18)
                            .mask { KeepsakeArt(keepsake: CategoryScene(category: badge.id).keepsake) }
                    }
                }
                .frame(width: disc, height: disc)
                .offset(y: -side * 0.03)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(badge.title)
        .accessibilityValue(badge.earned ? "Earned" : "Not earned yet")
    }
}

/// One keepsake, centred in the square.
private struct KeepsakeArt: View {
    let keepsake: Keepsake

    /// What each drawing covers, around the point where it touches down.
    private var bounds: CGRect {
        switch keepsake {
        case .croissant: return CGRect(x: -49, y: -60, width: 100, height: 68)
        case .cone: return CGRect(x: -28, y: -69, width: 56, height: 71)
        case .pigeon: return CGRect(x: -38, y: -52, width: 72, height: 54)
        case .splat: return CGRect(x: -43, y: -28, width: 89, height: 66)
        case .bust: return CGRect(x: -22, y: -70, width: 44, height: 72)
        case .ball: return CGRect(x: -22, y: -42, width: 44, height: 44)
        }
    }

    var body: some View {
        Canvas { context, size in
            let bounds = bounds
            let scale = min(size.width, size.height) * 0.64 / max(bounds.width, bounds.height)
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -bounds.midX, y: -bounds.midY)
            DenDrawing.keepsake(keepsake, in: context)
        }
    }
}

private struct Signpost: View {
    let number: Int
    let earned: Bool

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 100
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: scale, y: scale)
            let soft = GraphicsContext.Shading.color(Theme.ink.opacity(0.18))
            if earned { DenDrawing.shadow(x: 0, y: 34, width: 20, strength: 0.8, in: context) }
            context.fill(DenDrawing.box(-4, -34, 8, 68, 3), with: earned ? DenDrawing.hex(0x9C6B45) : soft)
            let top = Path(den: "M-27 -29H18L31 -14L18 1H-27Z")
            let low = Path(den: "M-17 7H19V21H-17L-26 14Z")
            context.fill(low, with: earned ? DenDrawing.hex(0xF47B41) : soft)
            // White under the soft board, so the post doesn't show through it.
            if !earned { context.fill(top, with: .color(.white)) }
            context.fill(top, with: earned ? .color(Theme.plum) : soft)
            context.draw(
                Text(verbatim: "\(number)")
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundColor(earned ? .white : Theme.ink.opacity(0.6)),
                at: CGPoint(x: -1, y: -14)
            )
        }
    }
}

private struct PlacePin: View {
    let number: Int
    let earned: Bool

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 100
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: scale, y: scale)
            let pin = Path(den: "M0 36C-10 22 -26 8 -26 -10C-26 -25 -14 -36 0 -36C14 -36 26 -25 26 -10C26 8 10 22 0 36Z")
            context.fill(pin, with: .color(earned ? Theme.berry : Theme.ink.opacity(0.18)))
            context.fill(DenDrawing.dot(0, -10, 17), with: .color(earned ? .white : .white.opacity(0.75)))
            context.draw(
                Text(verbatim: "\(number)")
                    .font(.system(size: 20, weight: .black, design: .rounded))
                    .foregroundColor(earned ? Theme.ink : Theme.ink.opacity(0.6)),
                at: CGPoint(x: 0, y: -10)
            )
        }
    }
}

/// Every badge, earned or not. Loads itself.
struct BadgesSection: View {
    @Environment(AppModel.self) private var app
    @State private var badges: [Badge]?
    @State private var failed = false
    @State private var selected: String?
    @State private var attempt = 0

    private let columns = [GridItem(.adaptive(minimum: 84), spacing: 12, alignment: .top)]

    var body: some View {
        VStack(spacing: 0) {
            if let badges {
                card(badges)
            } else if failed {
                HStack {
                    heading
                    Spacer()
                    Button("Try again") { attempt += 1 }
                        .buttonStyle(QuietButtonStyle())
                }
                .paperCard()
            } else {
                SkeletonCard(height: 260)
            }
        }
        .task(id: "\(app.userId)-\(app.revision)-\(attempt)") { await load() }
    }

    private var heading: some View {
        Text("Badges")
            .font(Theme.title(.title3))
            .foregroundStyle(Theme.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func card(_ badges: [Badge]) -> some View {
        let earned = badges.filter(\.earned).count
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                heading
                Spacer()
                Text("\(earned)/\(badges.count)")
                    .font(Theme.body(.subheadline).weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.plum)
                    .accessibilityLabel("\(earned) of \(badges.count) earned")
            }
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(badges) { badge in
                    BadgeCell(badge: badge, selected: selected == badge.id) {
                        selected = badge.id
                    }
                }
            }
        }
        .paperCard()
    }

    private func load() async {
        failed = false
        do {
            let loaded = try await BadgesAPI.load(app.api)
            badges = loaded
        } catch {
            // Keep what is already showing when a refresh fails.
            if !Task.isCancelled { failed = true }
        }
    }
}

private struct BadgeCell: View {
    let badge: Badge
    let selected: Bool
    let onTap: () -> Void
    @State private var spins = 0
    @State private var wobbles = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var earnedDate: String? {
        badge.earnedAt.flatMap(WireDate.parse)?.formatted(date: .abbreviated, time: .omitted)
    }

    private var showsProgress: Bool { badge.kind != "category" && !badge.earned }

    var body: some View {
        Button {
            onTap()
            guard !reduceMotion else { return }
            if badge.earned {
                withAnimation(.spring(duration: 0.7, bounce: 0.3)) { spins += 1 }
            } else {
                wobbles += 1
            }
        } label: {
            VStack(spacing: 4) {
                BadgeMedal(badge: badge)
                    .frame(width: 72, height: 72)
                    .rotation3DEffect(.degrees(Double(spins) * 360), axis: (x: 0, y: 1, z: 0))
                    .keyframeAnimator(initialValue: 0.0, trigger: wobbles) { view, angle in
                        view.rotationEffect(.degrees(angle))
                    } keyframes: { _ in
                        LinearKeyframe(-9, duration: 0.08)
                        LinearKeyframe(8, duration: 0.1)
                        LinearKeyframe(-5, duration: 0.1)
                        LinearKeyframe(0, duration: 0.09)
                    }
                Text(badge.title)
                    .font(Theme.body(.caption).weight(.bold))
                    .foregroundStyle(badge.earned ? Theme.ink : Theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                // One line, kept even when empty, so tapping never moves the grid.
                Text(selected ? earnedDate ?? (showsProgress ? "\(badge.have)/\(badge.need)" : " ") : " ")
                    .font(Theme.body(.caption2).weight(.bold))
                    .foregroundStyle(Theme.plum)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .opacity(selected || !showsProgress ? 1 : 0)
                    .overlay {
                        if showsProgress && !selected { progressBar }
                    }
            }
            .frame(maxWidth: .infinity, minHeight: Theme.target)
            .contentShape(Rectangle())
        }
        .buttonStyle(SquishButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(badge.title)
        .accessibilityValue(spokenValue)
        .accessibilityAddTraits(.isButton)
    }

    private var progressBar: some View {
        Capsule()
            .fill(Theme.divider)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule()
                        .fill(Theme.plum)
                        .frame(width: badge.have > 0 ? max(6, geo.size.width * badge.progress) : 0)
                }
            }
            .frame(width: 52, height: 6)
    }

    private var spokenValue: String {
        if badge.earned { return earnedDate.map { "Earned \($0)" } ?? "Earned" }
        return badge.kind == "category" ? "Not earned yet" : "\(badge.have) of \(badge.need)"
    }
}
