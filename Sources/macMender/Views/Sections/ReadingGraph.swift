import SwiftUI

struct ReadingGraph: View {
    var points: [Double]
    let key: Reading
    var compact = false

    var body: some View {
        Canvas { context, size in
            guard !points.isEmpty else { return }
            let percent = [Reading.cpu, .gpu, .memory, .battery, .storage].contains(key)
            let high = percent ? 100 : max(points.max() ?? 0, 1) * 1.06
            let values = points.count > 1 ? points : points + points
            let stride = size.width / Double(values.count - 1)
            var line = Path()
            var last = CGPoint.zero
            for (index, value) in values.enumerated() {
                let point = CGPoint(x: CGFloat(index) * stride, y: 2 + (size.height - 4) * (1 - min(1, max(0, value / high))))
                if index == 0 { line.move(to: point) }
                else {
                    line.addCurve(to: point, control1: CGPoint(x: point.x - stride / 2, y: last.y),
                                  control2: CGPoint(x: point.x - stride / 2, y: point.y))
                }
                last = point
            }
            var area = line
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.addLine(to: CGPoint(x: 0, y: size.height))
            area.closeSubpath()
            context.fill(area, with: .linearGradient(Gradient(colors: [key.tint.opacity(0.55), key.tint.opacity(0.04)]),
                                                      startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(line, with: .color(key.tint), style: StrokeStyle(lineWidth: compact ? 1.6 : 2, lineCap: .round, lineJoin: .round))
        }.accessibilityHidden(true)
    }
}
