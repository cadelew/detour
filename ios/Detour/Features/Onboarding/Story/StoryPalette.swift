import SwiftUI
import UIKit

enum StoryPalette {
    static let canvas = Theme.canvas
    static let forest = Theme.forest
    static let lime = Theme.lime
    static let ink = Theme.ink
    static let coral = Color(red: 255 / 255, green: 138 / 255, blue: 102 / 255)
    static let sky = Color(red: 143 / 255, green: 211 / 255, blue: 255 / 255)
    static let sun = Color(red: 255 / 255, green: 201 / 255, blue: 60 / 255)
    static let grape = Color(red: 75 / 255, green: 46 / 255, blue: 131 / 255)

    static func sceneColor(progress: Double) -> Color {
        let last = Double(StoryPage.lastIndex)
        let clamped = min(max(progress, 0), last)
        let index = min(Int(clamped.rounded(.down)), max(StoryPage.lastIndex - 1, 0))
        let t = clamped - Double(index)
        let from = StoryPage(rawValue: index) ?? .welcome
        let to = StoryPage(rawValue: min(index + 1, StoryPage.lastIndex)) ?? .launch
        return blend(sceneColor(for: from), sceneColor(for: to), t: t)
    }

    static func sceneColor(for page: StoryPage) -> Color {
        switch page {
        case .welcome: return canvas
        case .name: return coral
        case .scroll: return sky
        case .age: return Color(red: 92 / 255, green: 148 / 255, blue: 168 / 255)
        case .payoff: return forest
        case .promise: return sun
        case .blocker: return Color(red: 232 / 255, green: 154 / 255, blue: 92 / 255)
        case .reflection: return Color(red: 168 / 255, green: 196 / 255, blue: 112 / 255)
        case .cravings: return grape
        case .length: return Color(red: 132 / 255, green: 176 / 255, blue: 96 / 255)
        case .launch: return lime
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
