import SwiftUI

/// A six-armed snowflake for streak freezes. Faded when that slot is empty.
struct Snowflake: View {
    var filled = true

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: side / 40, y: side / 40)
            context.fill(Path(ellipseIn: CGRect(x: -20, y: -20, width: 40, height: 40)),
                         with: .color(filled ? Color(denHex: 0x6DAED4) : Theme.ink.opacity(0.1)))
            let arm = Path(den: "M0 0V-13M0 -8L-4 -12M0 -8L4 -12")
            for turn in 0..<6 {
                var spoke = context
                spoke.rotate(by: .degrees(Double(turn) * 60))
                spoke.stroke(arm, with: .color(.white), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Furniture that isn't for sale yet, drawn flat like the den.
enum Furniture: String, CaseIterable {
    case lamp, chair, bed, plant

    var tint: Color {
        switch self {
        case .lamp: return Theme.lavender
        case .chair: return Theme.sage
        case .bed: return Theme.sky
        case .plant: return Theme.peach
        }
    }
}

struct FurnitureArt: View {
    var item: Furniture

    var body: some View {
        Canvas { context, size in
            // Drawn on a 100 by 100 tile.
            let side = min(size.width, size.height)
            context.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
            context.scaleBy(x: side / 100, y: side / 100)

            func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: UInt32) {
                context.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r, style: .continuous),
                             with: .color(Color(denHex: color)))
            }

            switch item {
            case .lamp:
                box(47, 38, 6, 46, 3, 0x4B3A68)
                box(32, 80, 36, 8, 4, 0x4B3A68)
                context.fill(Path(den: "M36 14H64L76 46H24Z"), with: .color(Color(denHex: 0xF0C56E)))
            case .chair:
                box(26, 72, 8, 16, 3, 0x4B3A68)
                box(66, 72, 8, 16, 3, 0x4B3A68)
                box(24, 16, 52, 52, 18, 0xEE7F68)
                box(14, 46, 18, 32, 9, 0xE07060)
                box(68, 46, 18, 32, 9, 0xE07060)
                box(28, 56, 44, 22, 8, 0xF58A78)
            case .bed:
                box(10, 30, 12, 58, 5, 0xB96F52)
                box(80, 52, 10, 36, 5, 0xB96F52)
                box(20, 58, 62, 20, 5, 0xF6EFE0)
                box(25, 49, 22, 14, 7, 0xFFFFFF)
                box(46, 55, 38, 23, 7, 0x7D62A3)
            case .plant:
                for leaf in [CGRect(x: 38, y: 12, width: 24, height: 50), CGRect(x: 53, y: 28, width: 32, height: 36), CGRect(x: 17, y: 32, width: 30, height: 34)] {
                    context.fill(Path(ellipseIn: leaf), with: .color(Color(denHex: 0x5E9A62)))
                }
                box(30, 58, 40, 30, 9, 0xB96F52)
                box(27, 56, 46, 10, 5, 0xA65F45)
            }
        }
        .accessibilityHidden(true)
    }
}
