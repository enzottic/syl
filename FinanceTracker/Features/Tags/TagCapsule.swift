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
            label
                .accessibilityLabel("Tag: \(tag.name)")
                .overlay {
                    if aiSuggested && !reduceMotion { rainbowGlow }
                }
        }
    }

    private var label: some View {
        HStack(spacing: 5) {
            TagGlyphView(tag: tag)
                .foregroundStyle(tag.color)
                .accessibilityHidden(true)
            Text(tag.name)
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(DashboardCardStyle.label)
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(minHeight: 39)
        .background(isSelected ? Color.cardBackground.mix(with: tag.color, by: 0.14) : .cardBackground, in: .capsule)
        .overlay {
            Capsule().strokeBorder(isSelected ? tag.color : .secondary.opacity(0.2), lineWidth: isSelected ? 1.5 : 1)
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
