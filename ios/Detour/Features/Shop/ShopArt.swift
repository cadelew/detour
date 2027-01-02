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
