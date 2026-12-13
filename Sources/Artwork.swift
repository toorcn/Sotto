import SwiftUI

extension Color {
    static let surface = Color(red: 0.085, green: 0.088, blue: 0.103)
    static let well = Color(red: 0.119, green: 0.123, blue: 0.144)
    static let lilac = Color(red: 0.794, green: 0.753, blue: 1)
    static let ash = Color(white: 0.68)
    static let line = Color.white.opacity(0.103)
    static let active = Color(red: 0.48, green: 0.91, blue: 0.72)
}

struct Mark: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            for n in 0..<3 {
                let y = Double(n) * h * 0.225 + h * 0.27
                var line = Path()
                line.move(to: CGPoint(x: w * 0.04, y: y))
                line.addCurve(to: CGPoint(x: w * 0.96, y: y),
                              control1: CGPoint(x: w * 0.53, y: y + h * 0.31),
                              control2: CGPoint(x: w * 0.47, y: y - h * 0.31))
                context.stroke(line, with: .color(.lilac), style: StrokeStyle(lineWidth: w * 0.091, lineCap: .round))
            }
        }.frame(width: 25, height: 25).accessibilityHidden(true)
    }
}

