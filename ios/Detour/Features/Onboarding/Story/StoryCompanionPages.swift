import SwiftUI

// MARK: Landing

/// A ship drops in, you knock on the hatch, and an alien runs out.
struct StoryLanding: View {
    var companion: Companion
    @Binding var arrived: Bool
    var active: Bool
    /// The ship is already down and open, and this one runs straight out.
    var parked = false
    /// Your own alien, when the one landing belongs to a friend. It comes over to say hi.
    var greeter: Companion?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false
    @State private var knocks = 0
    @State private var tilt = 0.0
    @State private var squashed = false
    @State private var open = false
    @State private var exit: Date?
    @State private var party = 0
    @State private var together = false
    @State private var sound = DenSound()

    static let knocksToOpen = 5
    private static let captions = ["Knock on the hatch.", "Something moved.", "It knocked back.", "The hatch is stuck.", "One more!"]

    var body: some View {
        VStack(spacing: Theme.rhythm * 2) {
            ZStack(alignment: .bottom) {
                Button(action: knock) {
                    Canvas { context, size in
                        context.translateBy(x: size.width / 2, y: size.height - 14)
                        context.scaleBy(x: 1.25, y: 1.25)
                        DenDrawing.ship(lights: companion.look.color, hatch: open ? 1 : 0, passenger: open || arrived ? nil : companion.look, in: context)
                    }
                    .frame(width: 310, height: 250)
                    .scaleEffect(x: squashed ? 1.05 : 1, y: squashed ? 0.92 : 1, anchor: .bottom)
                    .rotationEffect(.degrees(landed ? tilt : -14), anchor: .bottom)
                    .contentShape(Rectangle())
                }
                .buttonStyle(StillButtonStyle())
                .allowsHitTesting(landed && !open)
                .accessibilityHidden(open)
                .accessibilityLabel("Spaceship")
                .accessibilityValue(knocks == 0 ? "" : "Knocked \(knocks) of \(Self.knocksToOpen)")
                .accessibilityHint("Knocks on the hatch")
                .accessibilityIdentifier("story-ship")
                .offset(y: landed ? -76 : -760)

                if let exit { AlienRun(look: companion.look, start: exit) }
                if arrived {
                    PokeableAlien(companion: companion, height: 190, cheering: party > 0)
                        .scaleEffect(together ? 0.78 : 1, anchor: .bottom)
                        .offset(x: together ? 80 : 0)
                    if let greeter {
                        PokeableAlien(companion: greeter, height: 190, cheering: true)
                            .scaleEffect(0.78, anchor: .bottom)
                            .offset(x: together ? -80 : -420)
                    }
                }
                ConfettiBurst(trigger: party).frame(height: 330)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 350)

            Text(arrived ? arrivedCaption : !landed ? "Incoming…" : open ? "Oh. It's fast." : Self.captions[min(knocks, 4)])
                .font(Theme.title(.title3))
                .foregroundStyle(Theme.plum)
                .frame(maxWidth: .infinity)
                .transaction { $0.animation = nil }
        }
        .onAppear {
            sound.prepare()
            guard arrived else { return }
            (landed, open) = (true, true)
        }
        .task(id: active) {
            guard active, !landed else { return }
            if parked {
                (landed, open) = (true, true)
                runOut()
            } else {
                await land()
            }
        }
    }

    private var arrivedCaption: String {
        greeter.map { "From the same planet as \($0.displayName)." } ?? "This one found you." //Not sure about this line
    }

    private func land() async {
        if !reduceMotion {
            try? await Task.sleep(for: .seconds(0.45))
            guard !Task.isCancelled else { return }
        }
        withAnimation(reduceMotion ? nil : .easeIn(duration: 0.9)) { landed = true }
        if !reduceMotion {
            // Rumbles harder the closer it gets.
            for step in 0..<9 {
                Haptics.build(Double(step) / 9)
                try? await Task.sleep(for: .seconds(0.1))
            }
        }
        sound.slap(1)
        rock(6)
    }

    private func knock() {
        guard landed, !open else { return }
        knocks += 1
        sound.knock(Double(knocks) / Double(Self.knocksToOpen))
        guard knocks >= Self.knocksToOpen else {
            rock(2 + Double(knocks))
            return
        }
        withAnimation(.easeOut(duration: 0.25)) { open = true }
        runOut()
    }

    private func runOut() {
        Task {
            if !reduceMotion {
                exit = .now
                sound.whee(companion.look.pitch)
                // Little feet.
                for step in 0..<14 {
                    Haptics.build(step.isMultiple(of: 2) ? 0.35 : 0.1)
                    try? await Task.sleep(for: .seconds(AlienRun.seconds / 14))
                }
            }
            exit = nil
            arrived = true
            party += 1
            Haptics.success()
            sound.fanfare()
            guard greeter != nil else { return }
            if !reduceMotion { try? await Task.sleep(for: .seconds(0.5)) }
            withAnimation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.35)) { together = true }
        }
    }

    private func rock(_ degrees: Double) {
        guard !reduceMotion else { return }
        withAnimation(.easeOut(duration: 0.07)) {
            tilt = knocks.isMultiple(of: 2) ? degrees : -degrees
            squashed = true
        } completion: {
            withAnimation(.spring(duration: 0.55, bounce: 0.7)) {
                tilt = 0
                squashed = false
            }
        }
    }
}

/// No dimming: the ship does its own rocking.
private struct StillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

/// Out of the hatch, a lap to each side, and a stop right in front of you.
private struct AlienRun: View {
    var look: AlienLook
    var start: Date

    static let seconds = 2.0
    /// When, how far across, and how close it is.
    private static let route: [(t: Double, x: Double, near: Double)] = [(0, 0, 0), (0.3, 105, 0.45), (0.72, -105, 0.85), (1, 0, 1)]

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let t = min(1, max(0, timeline.date.timeIntervalSince(start) / Self.seconds))
                let leg = Self.route.indices.dropFirst().first { t <= Self.route[$0].t } ?? 3
                let (from, to) = (Self.route[leg - 1], Self.route[leg])
                let raw = (t - from.t) / (to.t - from.t), ease = raw * raw * (3 - 2 * raw)
                let near = from.near + (to.near - from.near) * ease
                let step = sin(t * 60)
                let scale = (0.42 + 0.58 * near) * 190 / (look.height + 46)
                context.translateBy(x: size.width / 2 + from.x + (to.x - from.x) * ease,
                                    y: size.height - 4 - 96 * (1 - near) - abs(step) * 12)
                context.scaleBy(x: scale, y: scale)
                context.rotate(by: .degrees(step * 5))
                DenDrawing.alien(look, pose: AlienPose(arm: 100, wave: step * 25, stride: step * 32, mouth: .open,
                                                       gaze: CGPoint(x: to.x == from.x ? 0 : to.x > from.x ? 0.9 : -0.9, y: 0)), in: context)
            }
        }
        .frame(height: 350)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension DenDrawing {
    /// About 230 wide and 175 tall, standing on the origin. `passenger` peeks out of the dome.
    static func ship(lights: Color, hatch: CGFloat, passenger: AlienLook?, flying: Bool = false, in context: GraphicsContext) {
        func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
        }
        let metal = Color(denHex: 0x6FA5DE), shade = Color(denHex: 0x4F83C0)
        if !flying { shadow(x: 0, y: 2, width: 96, strength: 1, in: context) }
        context.stroke(Path(den: "M-62 -36L-78 -4M62 -36L78 -4"), with: .color(shade), style: StrokeStyle(lineWidth: 11, lineCap: .round))

        var dome = context
        dome.clip(to: oval(0, -112, 60, 62))
        dome.fill(oval(0, -112, 60, 62), with: .color(Color(denHex: 0xD6EEF7)))
        if let passenger {
            var seat = dome
            seat.translateBy(x: 0, y: -146 + passenger.height * 0.62)
            seat.scaleBy(x: 0.72, y: 0.72)
            alien(passenger, pose: AlienPose(mouth: .oh, gaze: CGPoint(x: 0, y: 0.6)), in: seat)
        }
        dome.fill(oval(-28, -146, 9, 14), with: .color(.white.opacity(0.8)))

        context.fill(oval(0, -72, 114, 46), with: .color(metal))
        var belly = context
        belly.clip(to: oval(0, -72, 114, 46))
        belly.fill(oval(0, -30, 130, 38), with: .color(shade))
        for x in [CGFloat(-88), -58, 58, 88] {
            context.fill(oval(x, -78 + abs(x) * 0.04, 8, 8), with: .color(lights))
        }
        let door = Path { path in
            path.addArc(center: CGPoint(x: 0, y: -68), radius: 28, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            path.addLine(to: CGPoint(x: 28, y: -28))
            path.addLine(to: CGPoint(x: -28, y: -28))
            path.closeSubpath()
        }
        context.fill(door, with: .color(ink))
        if hatch > 0 {
            context.fill(Path(den: "M-26 -30L26 -30L38 2L-38 2Z"), with: .color(Color(denHex: 0xC9E1F7)))
        } else {
            context.fill(door, with: .color(Color(denHex: 0xC9E1F7)))
            context.stroke(door, with: .color(shade), lineWidth: 4)
            context.fill(oval(0, -68, 12, 12), with: .color(ink))
        }
    }
}

// MARK: Becoming its guide

struct StorySpeech: View {
    var text: String

    var body: some View {
        VStack(spacing: 0) {
            Text(text)
                .font(Theme.title(.title2))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 22)
                .padding(.vertical, 16)
                .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            // The tail points at whoever is talking.
            Path { path in
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: 30, y: 0))
                path.addLine(to: CGPoint(x: 10, y: 20))
                path.closeSubpath()
            }
            .fill(.white)
            .frame(width: 30, height: 20)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// The alien mulls the name over, tries it out, then decides it loves it.
struct StoryNameReaction: View {
    var companion: Companion
    var active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var beat = 0
    @State private var sound = DenSound()

    private var line: String {
        switch beat {
        case 0: return "…"
        case 1: return "Hmm."
        case 2: return "\(companion.displayName)…"
        default: return "\(companion.displayName)? I love it!"
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            StorySpeech(text: line)
                .contentTransition(.opacity)
                .accessibilityIdentifier("story-reaction")
            PokeableAlien(companion: companion, height: 320, cheering: beat >= 3)
                .rotationEffect(.degrees(reduceMotion || beat >= 3 ? 0 : beat == 1 ? -7 : beat == 2 ? 7 : 0), anchor: .bottom)
                .background { ConfettiBurst(trigger: beat >= 3 ? 1 : 0).frame(width: 600, height: 600) }
        }
        .frame(maxWidth: .infinity)
        .task(id: active) {
            guard active, beat < 3 else { return }
            for next in 1...3 {
                try? await Task.sleep(for: .seconds(0.9))
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.4)) { beat = next }
                if next < 3 { Haptics.tick() }
            }
            Haptics.success()
            sound.fanfare()
        }
    }
}

struct StoryVisitorPass: View {
    var companion: Companion
    var guide: String?
    var active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stamped = false

    var body: some View {
        VStack(spacing: 10) {
            Text("Earth visitor pass")
                .font(Theme.body(.subheadline).weight(.bold))
                .foregroundStyle(Theme.inkSoft)
            AlienView(alien: companion.alien, coat: companion.coat)
                .frame(height: 150)
                .frame(maxWidth: .infinity)
                .padding(.top, 20)
                .background(Theme.sky, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            Text(companion.displayName)
                .font(Theme.title(.largeTitle))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text("Guide: \(guide ?? "You")")
                .font(Theme.title(.title3))
                .foregroundStyle(Theme.plum)
            Text("First time on Earth. Be patient.")
                .font(Theme.body(.footnote))
                .foregroundStyle(Theme.inkSoft)
        }
        .padding(Theme.margin)
        .background(.white, in: RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
        .overlay(alignment: .topTrailing) {
            Text("APPROVED")
                .font(Theme.title(.title2))
                .foregroundStyle(Theme.berry)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.berry, lineWidth: 4))
                .rotationEffect(.degrees(12))
                .scaleEffect(stamped || reduceMotion ? 1 : 2.4)
                .opacity(stamped ? 1 : 0)
                .offset(x: -14, y: 62)
        }
        .accessibilityElement(children: .combine)
        .task(id: active) {
            guard active, !stamped else { return }
            try? await Task.sleep(for: .seconds(0.7))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.16)) { stamped = true }
            try? await Task.sleep(for: .seconds(0.15))
            Haptics.thud()
        }
    }
}

// MARK: The first, tiny detour

enum TinyFind: String, CaseIterable, Identifiable, Sendable {
    case cup, clock, light, weird

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cup: return "A cup"
        case .clock: return "A clock"
        case .light: return "A light"
        case .weird: return "Something weirder"
        }
    }
}

struct StoryTinyDetour: View {
    var companion: Companion
    @Binding var find: TinyFind?
    var active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var looking = false
    @State private var looked = false
    @State private var left = Self.seconds

    private static let seconds = 10

    var body: some View {
        VStack(spacing: Theme.rhythm * 2) {
            if looked || find != nil {
                Text("What did you find?")
                    .font(Theme.title(.title2))
                    .foregroundStyle(Theme.plum)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(TinyFind.allCases) { option in
                    StoryChoiceButton(title: option.title, selected: find == option, onDark: false, identifier: "story-find-\(option.rawValue)") {
                        find = option
                    }
                }
            } else {
                ZStack {
                    Circle().stroke(.white.opacity(0.6), lineWidth: 16)
                    Circle()
                        .trim(from: 0, to: Double(left) / Double(Self.seconds))
                        .stroke(Theme.plum, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(reduceMotion ? nil : .linear(duration: 1), value: left)
                    if looking {
                        Text("\(left)")
                            .font(.system(size: 84, weight: .black, design: .rounded))
                            .foregroundStyle(Theme.plum)
                            .contentTransition(.numericText(countsDown: true))
                    } else {
                        AlienView(alien: companion.alien, coat: companion.coat).frame(height: 120)
                    }
                }
                .frame(width: 210, height: 210)
                .padding(.vertical, Theme.rhythm)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(looking ? "\(left) seconds left" : "Ten second timer")

                Button(looking ? "Found one" : "Start looking") {
                    if looking { finish() } else { looking = true }
                }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier(looking ? "story-found" : "story-look")
            }
        }
        .task(id: looking) {
            guard looking else { return }
            while left > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                withAnimation { left -= 1 }
                Haptics.build(1 - Double(left) / Double(Self.seconds))
            }
            finish()
        }
        .onChange(of: active) { _, active in
            guard !active, !looked else { return }
            looking = false
            left = Self.seconds
        }
    }

    private func finish() {
        guard !looked else { return }
        looking = false
        withAnimation(.spring(duration: 0.4, bounce: 0.3)) { looked = true }
        Haptics.success()
    }
}

/// Pops when the page arrives.
struct StoryCelebration: View {
    var companion: Companion
    var active: Bool
    @State private var party = 0
    @State private var sound = DenSound()

    var body: some View {
        PokeableAlien(companion: companion, height: 220, cheering: party > 0)
            .frame(maxWidth: .infinity)
            .padding(.top, 36)
            .background { ConfettiBurst(trigger: party).frame(width: 600, height: 600) }
            .task(id: active) {
                guard active, party == 0 else { return }
                try? await Task.sleep(for: .seconds(0.35))
                guard !Task.isCancelled else { return }
                party += 1
                Haptics.success()
                sound.fanfare()
            }
    }
}

// MARK: The promise

enum DetourPace: String, CaseIterable, Identifiable, Sendable {
    case daily, often, weekly, whenever

    var id: String { rawValue }

    var title: String {
        switch self {
        case .daily: return "Every day"
        case .weekly: return "Once a week"
        case .often: return "A few times a week"
        case .whenever: return "Whenever the mood hits"
        }
    }

    var promise: String {
        switch self {
        case .daily: return "every day"
        case .weekly: return "once a week"
        case .often: return "a few times a week"
        case .whenever: return "whenever the mood hits"
        }
    }
}

/// Hold it down. It buzzes harder the closer you get, and lets go if you do.
struct StoryPledgeButton: View {
    @Binding var pledged: Bool
    @State private var holding = false
    @State private var party = 0
    @State private var sound = DenSound()

    static let hold = 1.6

    var body: some View {
        VStack(spacing: Theme.rhythm * 2) {
            ZStack {
                Circle().fill(.white)
                Circle()
                    .fill(Theme.lime)
                    .scaleEffect(pledged || holding ? 1 : 0.02)
                    .animation(holding ? .linear(duration: Self.hold) : .spring(duration: 0.4), value: holding)
                Image(systemName: pledged ? "checkmark" : "hand.raised.fill")
                    .font(.system(size: 64, weight: .black))
                    .foregroundStyle(Theme.plum)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: 176, height: 176)
            .scaleEffect(holding ? 0.94 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.4), value: holding)
            .contentShape(Circle())
            .onLongPressGesture(minimumDuration: Self.hold, maximumDistance: 60, perform: seal) { pressing in
                holding = pressing && !pledged
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(pledged ? "Promised" : "Hold to promise")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, seal)
            .accessibilityIdentifier("story-pledge")
            .background { ConfettiBurst(trigger: party).frame(width: 600, height: 600) }

            Text(pledged ? "No take-backs." : holding ? "Keep holding…" : "Hold to promise")
                .font(Theme.title(.title3))
                .foregroundStyle(Theme.plum)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Theme.rhythm)
        .task(id: holding) {
            guard holding else { return }
            for step in 0..<16 {
                Haptics.build(Double(step) / 16)
                try? await Task.sleep(for: .seconds(Self.hold / 16))
                guard !Task.isCancelled else { return }
            }
        }
    }

    private func seal() {
        guard !pledged else { return }
        pledged = true
        holding = false
        party += 1
        Haptics.thud()
        sound.fanfare()
    }
}
