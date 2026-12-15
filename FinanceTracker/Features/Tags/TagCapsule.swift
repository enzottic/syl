import SwiftUI
import SwiftData
import SageKit

struct TagCapsule: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let tag: ExpenseTag
    var aiSuggested: Bool = false
    var isSelected: Bool = true

    private static let borderWidth: CGFloat = 2.5
    private static let rainbow: [Color] = [.red, .orange, .yellow, .green, .blue, .purple, .red]

    var body: some View {
        if !tag.isDeleted {
            Text(glyph: tag.glyph, name: tag.name)
                .foregroundStyle(.primary)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(isSelected ? AnyShapeStyle(tag.color.quaternary) : AnyShapeStyle(.cardBackground)))
                .accessibilityLabel("Tag: \(tag.name)")
                .overlay {
                    if isSelected {
                        Capsule().strokeBorder(tag.color, lineWidth: Self.borderWidth)
                    } else {
                        Capsule().strokeBorder(Color.secondary.opacity(0.3), lineWidth: Self.borderWidth)
                    }
                }
                .overlay {
                    if aiSuggested && !reduceMotion { rainbowGlow }
                }
        }
    }

    private struct Glow {
        var rotation = 0.0
        var opacity = 0.0
    }

    private var rainbowGlow: some View {
        KeyframeAnimator(initialValue: Glow(), repeating: false) { glow in
            let gradient = AngularGradient(colors: Self.rainbow, center: .center, angle: .degrees(glow.rotation))
            ZStack {
                Capsule().stroke(gradient, lineWidth: Self.borderWidth * 2.5).blur(radius: 7)
                Capsule().stroke(gradient, lineWidth: Self.borderWidth * 1.4).blur(radius: 2.5)
                Capsule().strokeBorder(gradient, lineWidth: Self.borderWidth * 0.8)
            }
            .opacity(glow.opacity)
        } keyframes: { _ in
            KeyframeTrack(\.rotation) {
                LinearKeyframe(360, duration: 2)
            }
            KeyframeTrack(\.opacity) {
                CubicKeyframe(0.5, duration: 0.45)
                LinearKeyframe(0.5, duration: 1.55)
                CubicKeyframe(0, duration: 0.9)
            }
        }
        .allowsHitTesting(false)
    }
}

#Preview {
    VStack(spacing: 12) {
        TagCapsule(tag: ExpenseTag.dining)
        TagCapsule(tag: ExpenseTag.dining, aiSuggested: true)
        TagCapsule(tag: ExpenseTag.dining, isSelected: false)
    }
}
