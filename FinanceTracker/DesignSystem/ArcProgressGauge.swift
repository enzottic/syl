import SwiftUI

@Animatable
struct ArcProgressGauge: View {
    var progress: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height)
            let radius = min(center.x, center.y)
            let angle = Angle.degrees(180 + 180 * progress)
            let stroke = StrokeStyle(lineWidth: 10, lineCap: .round)
            let arc = Path { path in
                path.addArc(center: center, radius: radius, startAngle: .degrees(180),
                            endAngle: .degrees(360), clockwise: false)
            }

            arc.stroke(tint.opacity(0.16), style: stroke)
            arc.trimmedPath(from: 0, to: progress).stroke(tint, style: stroke)

            let sun = Color(red: 1, green: 0.74, blue: 0.26)
            Circle()
                .fill(sun)
                .overlay { Circle().strokeBorder(.white.opacity(0.9), lineWidth: 3) }
                .frame(width: 21, height: 21)
                .padding(8)
                .background(sun.opacity(0.25), in: Circle())
                .position(x: center.x + radius * cos(angle.radians),
                          y: center.y + radius * sin(angle.radians))
        }
        .aspectRatio(2, contentMode: .fit)
        .padding(19)
        .accessibilityHidden(true)
    }
}

#Preview {
    ArcProgressGauge(progress: 0.44, tint: .sageTint)
        .background { DaylightBackground() }
}
