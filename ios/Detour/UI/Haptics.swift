import UIKit

/// The app's one set of vibrations, so the same kind of moment always feels the same.
@MainActor
enum Haptics {
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let selection = UISelectionFeedbackGenerator()
    private static let notice = UINotificationFeedbackGenerator()

    /// A finger going down on anything that squishes.
    static func press() { soft.impactOccurred(intensity: 0.7) }
    /// A small step: a page turning, a number counting, a slider passing a stop.
    static func tick() { selection.selectionChanged() }
    /// Something building up. `strength` runs from 0 to 1.
    static func build(_ strength: Double) { rigid.impactOccurred(intensity: 0.3 + 0.7 * min(max(strength, 0), 1)) }
    /// Something landing for good.
    static func thud() { heavy.impactOccurred() }
    static func success() { notice.notificationOccurred(.success) }
    static func warning() { notice.notificationOccurred(.warning) }
    static func failure() { notice.notificationOccurred(.error) }
}
