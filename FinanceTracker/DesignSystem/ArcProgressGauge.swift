import SwiftUI

@Animatable
struct ArcProgressGauge: View {
    var progress: Double
    let tint: Color
    @AnimatableIgnored var lineWidth: CGFloat = 10

    var body: some View {
        GeometryReader { proxy in
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height)
            let radius = min(center.x, center.y)
            let angle = Angle.degrees(180 + 180 * progress)
            let stroke = StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            let arc = Path { path in
                path.addArc(center: center, radius: radius, startAngle: .degrees(180),
                            endAngle: .degrees(360), clockwise: false)
            }

            arc.stroke(tint.opacity(0.16), style: stroke)
            arc.trimmedPath(from: 0, to: progress).stroke(tint, style: stroke)

            Circle()
                .fill(tint)
                .overlay { Circle().strokeBorder(.white.opacity(0.9), lineWidth: lineWidth * 0.3) }
                .frame(width: lineWidth * 2.1, height: lineWidth * 2.1)
                .padding(lineWidth * 0.8)
                .background(tint.opacity(0.25), in: Circle())
                .position(x: center.x + radius * cos(angle.radians),
                          y: center.y + radius * sin(angle.radians))
        }
        .aspectRatio(2, contentMode: .fit)
        .padding(lineWidth * 1.9)
        .accessibilityHidden(true)
    }
}

#Preview {
    ArcProgressGauge(progress: 0.44, tint: .sageTint)
        .background { DaylightBackground() }
}
