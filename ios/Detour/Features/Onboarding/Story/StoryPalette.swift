import SwiftUI
import UIKit

enum StoryPalette {
    static func sceneColor(progress: Double) -> Color {
        let last = Double(StoryPage.lastIndex)
        let clamped = min(max(progress, 0), last)
        let index = min(Int(clamped.rounded(.down)), max(StoryPage.lastIndex - 1, 0))
        let t = clamped - Double(index)
        let from = StoryPage(rawValue: index) ?? .welcome
        let to = StoryPage(rawValue: min(index + 1, StoryPage.lastIndex)) ?? .pledge
        return blend(sceneColor(for: from), sceneColor(for: to), t: t)
    }

    static func sceneColor(for page: StoryPage) -> Color {
        switch page {
        case .welcome: return Theme.sage
        case .landing: return Theme.sun
        case .alienName: return Theme.peach
        case .alienReaction: return Theme.sun
        case .name: return Theme.lavender
        case .greeting: return Theme.peach
        case .guide: return Theme.sage
        case .gettingToKnow: return Theme.peach
        case .scroll: return Theme.sky
        case .age: return Theme.lavender
        case .payoff: return Theme.plum
        case .promise: return Theme.peach
        case .reality: return Theme.sage
        case .sideQuest: return Theme.sun
        case .blocker: return Theme.sky
        case .reflection: return Theme.lavender
        case .cravings: return Theme.plum
        case .length: return Theme.sky
        case .tinyDetour: return Theme.sun
        case .found: return Theme.sky
        case .pace: return Theme.lavender
        case .pledge: return Theme.peach
        }
    }

    private static func blend(_ a: Color, _ b: Color, t: Double) -> Color {
        let u = min(max(t, 0), 1)
        let left = UIColor(a)
        let right = UIColor(b)
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        left.getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        right.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        return Color(
            red: Double(ar + (br - ar) * u),
            green: Double(ag + (bg - ag) * u),
            blue: Double(ab + (bb - ab) * u),
            opacity: Double(aa + (ba - aa) * u)
        )
    }
}
