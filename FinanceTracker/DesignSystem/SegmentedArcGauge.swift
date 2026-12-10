import SwiftUI

struct ArcGaugeSegment: Identifiable {
    let id: String
    let fraction: Double
    let color: Color
}

/// A 240° arc filled by consecutive colored segments, each a fraction of the whole arc.
struct SegmentedArcGauge<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let segments: [ArcGaugeSegment]
    var lineWidth: CGFloat = 22
    @ViewBuilder var content: () -> Content

    private static var sweep: Double { 240 }
    /// The arc's bounding-box height relative to its radius: the ends dip
    /// below the center by sin(30°).
    private static var heightRatio: CGFloat { 1.5 }

    private var ranges: [(segment: ArcGaugeSegment, start: Double, end: Double)] {
        var start = 0.0
        return segments.compactMap { segment in
            let fraction = max(segment.fraction, 0)
            guard fraction > 0, start < 1 else { return nil }
            let end = min(start + fraction, 1)
            defer { start = end }
            return (segment, start, end)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let radius = max(0, min(
                (proxy.size.width - lineWidth) / 2,
                (proxy.size.height - lineWidth) / Self.heightRatio
            ))
            let center = CGPoint(x: proxy.size.width / 2, y: lineWidth / 2 + radius)

            ZStack {
                GaugeArc(center: center, radius: radius, sweep: Self.sweep)
                    .stroke(.secondary.opacity(0.18), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

                if let first = ranges.first {
                    Circle()
                        .fill(first.segment.color)
                        .frame(width: lineWidth, height: lineWidth)
                        .position(GaugeArc.point(at: 0, center: center, radius: radius, sweep: Self.sweep))
                }

                ForEach(ranges, id: \.segment.id) { range in
                    GaugeArc(center: center, radius: radius, sweep: Self.sweep)
                        .trim(from: range.start, to: range.end)
                        .stroke(range.segment.color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                }

                content()
                    .frame(width: max(0, (radius - lineWidth) * 2))
                    .position(x: center.x, y: proxy.size.height / 2 + lineWidth / 2)
            }
            .animation(reduceMotion ? nil : .dashboardProgress, value: ranges.map(\.end))
        }
        .aspectRatio(2 / Self.heightRatio, contentMode: .fit)
    }
}

private struct GaugeArc: Shape {
    let center: CGPoint
    let radius: CGFloat
    let sweep: Double

    private static func startAngle(sweep: Double) -> Double { 90 + (360 - sweep) / 2 }

    static func point(at progress: Double, center: CGPoint, radius: CGFloat, sweep: Double) -> CGPoint {
        let angle = Angle.degrees(startAngle(sweep: sweep) + sweep * progress).radians
        return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
    }

    func path(in rect: CGRect) -> Path {
        let start = Self.startAngle(sweep: sweep)
        var path = Path()
        path.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(start),
            endAngle: .degrees(start + sweep),
            clockwise: false
        )
        return path
    }
}

#Preview {
    SegmentedArcGauge(segments: [
        .init(id: "a", fraction: 0.39, color: .blue),
        .init(id: "b", fraction: 0.06, color: .orange),
        .init(id: "c", fraction: 0.08, color: .purple),
    ]) {
        Text(verbatim: "$2,665.32").font(.largeTitle.bold())
    }
    .padding()
}
