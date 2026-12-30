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
        let stops: [Color] = [canvas, coral, sky, sun, forest, grape, lime]
        let clamped = min(max(progress, 0), 6)
        let index = min(Int(clamped.rounded(.down)), 5)
        let t = clamped - Double(index)
        return blend(stops[index], stops[index + 1], t: t)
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
