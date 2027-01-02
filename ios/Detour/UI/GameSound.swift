import SwiftUI

/// The app's little reward sounds, synthesized like the den's. Sound only: pair it with `Haptics`.
/// Played as system sounds from a background queue, so the silent switch mutes them,
/// music keeps playing and the main thread never waits.
@MainActor
final class GameSound {
    static let shared = GameSound()

    private let clips = DenClips()
    /// Two bright notes, the second ringing.
    private static let coinClips = [DenClip(988, 988, 0.08, 0.16), DenClip(1319, 1319, 0.24, 0.18)]
    /// A soft pop up, then a small shine.
    private static let equipClips = [DenClip(330, 660, 0.09, 0.24, noise: 0.08), DenClip(880, 988, 0.14, 0.13)]

    private init() { clips.prepare(Self.coinClips + Self.equipClips + DenSound.fanfareClips) }

    func coin() { clips.play(Self.coinClips, every: 0.07) }
    func equip() { clips.play(Self.equipClips, every: 0.08) }
    func fanfare() { clips.play(DenSound.fanfareClips, every: 0.09) }
    /// One step up a scale of ten, for counting. Starts over after the tenth.
    func tick(_ index: Int) { clips.play(DenSound.tickClip(Int(index.magnitude % 10))) }
}

#Preview {
    VStack(spacing: 12) {
        Button("Coin") { GameSound.shared.coin() }
        Button("Equip") { GameSound.shared.equip() }
        Button("Fanfare") { GameSound.shared.fanfare() }
        Button("Tick") { GameSound.shared.tick(3) }
    }
    .buttonStyle(SecondaryButtonStyle())
    .padding(Theme.margin)
    .frame(maxHeight: .infinity)
    .background(Theme.sage)
}
