import SwiftUI
import SageKit

struct DaylightBackground: View {
    enum BottomEdge {
        case full
        case faded
        case curved(visibleFraction: CGFloat)
    }

    var bottomEdge: BottomEdge = .faded
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    static let surface = Color.sageBackground.mix(with: .cardBackground, by: 0.5)
    static let secondaryLabel = Color.primary.opacity(0.68)

    var body: some View {
        Group {
            switch bottomEdge {
            case .full:
                sky
            case .faded:
                sky.overlay(alignment: .bottom) {
                    LinearGradient(colors: [.sageBackground.opacity(0), .sageBackground],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 96)
                }
            case .curved(let visibleFraction):
                sky.clipShape(DaylightSky(visibleFraction: visibleFraction))
                    .padding(.bottom, -DaylightSky.rise)
            }
        }
        .ignoresSafeArea(edges: .horizontal)
    }

    @ViewBuilder
    private var sky: some View {
        let base = Color.sageBackground
        let warmth = Color(red: 1, green: 0.78, blue: 0.58)
        let sunlight = Color(red: 1, green: 0.91, blue: 0.62)
        let intensity = colorScheme == .dark ? 0.25 : 1.0

        if reduceTransparency {
            base
        } else {
            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.5], [0.5, 0.5], [1, 0.5],
                    [0, 1], [0.5, 1], [1, 1]
                ],
                colors: [
                    base, base.mix(with: .sage, by: 0.12 * intensity), base.mix(with: .sage, by: 0.36 * intensity),
                    base.mix(with: sunlight, by: 0.24 * intensity), base.mix(with: sunlight, by: 0.42 * intensity), base.mix(with: .sage, by: 0.25 * intensity),
                    base.mix(with: warmth, by: 0.6 * intensity), base.mix(with: sunlight, by: 0.45 * intensity), base.mix(with: .sage, by: 0.1 * intensity)
                ]
            )
        }
    }
}

@Animatable
private struct DaylightSky: Shape {
    static let rise: CGFloat = 20
    var visibleFraction: CGFloat

    func path(in rect: CGRect) -> Path {
        let bottom = rect.minY + rect.height * visibleFraction
        return Path { path in
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: bottom))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: bottom),
                              control: CGPoint(x: rect.midX, y: bottom - 2 * Self.rise))
            path.closeSubpath()
        }
    }
}
