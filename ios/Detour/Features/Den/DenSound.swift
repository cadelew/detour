import AudioToolbox
import UIKit

/// Haptics, plus squeaks and thuds synthesized into tiny clips the first time each is needed.
/// Clips play as system sounds from a background queue: the silent switch works, music keeps
/// playing, and a stuck audio device can't freeze the den.
@MainActor
final class DenSound {
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let clips = DenClips()

    /// Makes the sounds that have to land exactly on time.
    func prepare() {
        clips.prepare((0..<10).map(Self.tickClip) + [Self.slapClip(0.5), Self.slapClip(1)])
    }

    func poke(_ pitch: Double) { light.impactOccurred(); clips.play(DenClip(pitch, pitch * 1.7, 0.16, 0.3)) }
    func whee(_ pitch: Double) { light.impactOccurred(); clips.play(DenClip(pitch, pitch * 2.4, 0.32, 0.22)) }
    /// A knock on a stuck hatch, about to give. `progress` runs from 0 to 1.
    func knock(_ progress: Double) {
        heavy.impactOccurred(intensity: 0.35 + 0.65 * progress)
        clips.play(DenClip(260 + 260 * progress, 130, 0.09, 0.45, noise: 0.7))
    }

    func pickup() { light.impactOccurred(); clips.play(DenClip(300, 480, 0.08, 0.15)) }
    func land(_ speed: CGFloat) { clips.play(DenClip(130, 55, 0.13, speed > 900 ? 0.45 : 0.2, noise: 0.25)) }

    func slap(_ power: CGFloat) {
        heavy.impactOccurred(intensity: 0.6 + 0.4 * power)
        clips.play(Self.slapClip(power))
    }

    func tick(_ index: Int) {
        light.impactOccurred(intensity: 0.5)
        clips.play(Self.tickClip(index % 10))
    }

    func fanfare() {
        clips.play(Self.fanfareClips, every: 0.09)
    }

    static let fanfareClips = [0, 4, 7, 12].map { step in
        let pitch = 523 * pow(2, Double(step) / 12)
        return DenClip(pitch, pitch, 0.3, 0.2)
    }

    static func tickClip(_ index: Int) -> DenClip {
        let pitch = 523 * pow(2, Double([0, 2, 4, 7, 9, 12, 14, 16, 19, 21][index]) / 12)
        return DenClip(pitch, pitch, 0.14, 0.18)
    }

    private static func slapClip(_ power: CGFloat) -> DenClip { DenClip(170, 45, 0.2, power > 0.6 ? 0.9 : 0.6, noise: 0.7) }
}

struct DenClip: Hashable, Sendable {
    var from: Double, to: Double, seconds: Double, volume: Double, noise: Double

    init(_ from: Double, _ to: Double, _ seconds: Double, _ volume: Double, noise: Double = 0) {
        // Whole hertz keeps the number of distinct clips small.
        (self.from, self.to, self.seconds, self.volume, self.noise) = (from.rounded(), to.rounded(), seconds, volume, noise)
    }

    /// 16-bit mono WAV.
    func wav(rate: Int = 22_050) -> Data {
        let count = Int(seconds * Double(rate))
        var phase = 0.0
        var data = Data(capacity: 44 + count * 2)
        func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(Data("RIFF".utf8)); put(UInt32(36 + count * 2)); data.append(Data("WAVEfmt ".utf8))
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16))
        data.append(Data("data".utf8)); put(UInt32(count * 2))
        for index in 0..<count {
            let t = Double(index) / Double(count)
            phase += from * pow(to / from, t) / Double(rate)
            let wave = asin(sin(phase * 2 * .pi)) * 2 / .pi * pow(1 - t, 2) * min(1, Double(index) / 60)
            let hiss = noise > 0 ? Double.random(in: -1...1) * noise * pow(1 - t, 4) : 0
            put(Int16(max(-1, min(1, (wave + hiss) * volume)) * 32_000))
        }
        return data
    }
}

final class DenClips: @unchecked Sendable {
    /// Guards `ids`, and keeps every audio call off the main thread.
    private let queue = DispatchQueue(label: "app.detour.den-sound", qos: .userInitiated)
    private var ids: [DenClip: SystemSoundID] = [:]

    deinit { ids.values.forEach { AudioServicesDisposeSystemSoundID($0) } }

    func prepare(_ clips: [DenClip]) { queue.async { clips.forEach { _ = self.id($0) } } }

    func play(_ clip: DenClip, after delay: Double = 0) {
        let due = DispatchTime.now() + delay
        queue.asyncAfter(deadline: due) {
            // If audio stalled, skip what piled up instead of playing it all at once.
            guard DispatchTime.now() < due + 0.25, let id = self.id(clip) else { return }
            AudioServicesPlaySystemSound(id)
        }
    }

    /// One clip after another, `gap` seconds apart.
    func play(_ clips: [DenClip], every gap: Double) {
        for (index, clip) in clips.enumerated() { play(clip, after: Double(index) * gap) }
    }

    private func id(_ clip: DenClip) -> SystemSoundID? {
        if let id = ids[clip] { return id }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("den-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        var id: SystemSoundID = 0
        guard (try? clip.wav().write(to: url)) != nil,
              AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError else { return nil }
        ids[clip] = id
        return id
    }
}
