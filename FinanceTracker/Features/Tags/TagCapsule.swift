import SwiftUI
import SwiftData
import SageKit

struct TagCapsule: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let tag: ExpenseTag?
    let size: TagCapsuleSize
    var aiSuggested: Bool = false
    var isSelected: Bool = true

    enum TagCapsuleSize {
        case xsmall
        case small
        case medium
    }

    init(tag: ExpenseTag?, _ size: TagCapsuleSize = .small, aiSuggested: Bool = false, isSelected: Bool = true) {
        self.tag = tag
        self.size = size
        self.aiSuggested = aiSuggested
        self.isSelected = isSelected
    }

    var verticalPadding: CGFloat {
        switch size {
        case .xsmall: 2
        case .small: 4
        case .medium: 6
        }
    }
    
    var horizontalPadding: CGFloat {
        switch size {
        case .xsmall: 6
        case .small: 8
        case .medium: 12
        }
    }
    
    var font: Font {
        switch size {
        case .xsmall: .caption
        case .small: .footnote
        case .medium: .subheadline
        }
    }

    var borderWidth: CGFloat {
        switch size {
        case .xsmall: 1.5
        case .small: 2
        case .medium: 2.5
        }
    }

    private static let rainbow: [Color] = [.red, .orange, .yellow, .green, .blue, .purple, .red]

    var body: some View {
        if let tag, !tag.isDeleted {
            Text(glyph: tag.glyph, name: tag.name)
                .foregroundStyle(.primary)
                .font(font)
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, verticalPadding)
                .background(Capsule().fill(isSelected ? AnyShapeStyle(tag.color.quaternary) : AnyShapeStyle(.cardBackground)))
                .accessibilityLabel("Tag: \(tag.name)")
                .overlay {
                    if isSelected {
                        Capsule().strokeBorder(tag.color, lineWidth: borderWidth)
                    } else {
                        Capsule().strokeBorder(Color.secondary.opacity(0.3), lineWidth: borderWidth)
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
                Capsule().stroke(gradient, lineWidth: borderWidth * 2.5).blur(radius: 7)
                Capsule().stroke(gradient, lineWidth: borderWidth * 1.4).blur(radius: 2.5)
                Capsule().strokeBorder(gradient, lineWidth: borderWidth * 0.8)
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
        TagCapsule(tag: ExpenseTag.dining, .xsmall)
        TagCapsule(tag: ExpenseTag.dining, .small)
        TagCapsule(tag: ExpenseTag.dining, .medium)
        TagCapsule(tag: ExpenseTag.dining, .medium, aiSuggested: true)
        TagCapsule(tag: ExpenseTag.dining, .medium, isSelected: false)
    }
}
