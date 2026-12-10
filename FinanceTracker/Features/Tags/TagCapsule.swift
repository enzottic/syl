import SwiftUI
import SwiftData
import SageKit

struct TagCapsule: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let tag: ExpenseTag
    var aiSuggested: Bool = false
    /// Drives the selected/unselected treatment in pickers. Display-only uses leave this at
    /// `true` so the capsule reads at full strength.
    var isSelected: Bool = true

    private static let borderWidth: CGFloat = 2.5

    @State private var gradientRotation: Double = 0
    /// Drives the AI glow's fade in → hold → fade out. The capsule's own border stays put
    /// underneath, so the glow can come and go without leaving the chip unbordered.
    @State private var glowOpacity: Double = 0
    @State private var glowTask: Task<Void, Never>? = nil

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
                .overlay { rainbowGlow }
                .onAppear {
                    if aiSuggested, !reduceMotion { playGlow() }
                }
                .onChange(of: aiSuggested) { _, newValue in
                    if newValue, !reduceMotion {
                        playGlow()
                    } else {
                        glowTask?.cancel()
                        withAnimation(.easeOut(duration: 0.3)) { glowOpacity = 0 }
                    }
                }
                .onChange(of: reduceMotion) { _, shouldReduceMotion in
                    if shouldReduceMotion {
                        glowTask?.cancel()
                        glowOpacity = 0
                    } else if aiSuggested {
                        playGlow()
                    }
                }
        }
    }

    // MARK: - Rainbow Glow
    
    private var rainbowGlow: some View {
        let gradient = AngularGradient(
            colors: Self.rainbow,
            center: .center,
            angle: .degrees(gradientRotation)
        )
        return ZStack {
            Capsule().stroke(gradient, lineWidth: Self.borderWidth * 2.5).blur(radius: 7)
            Capsule().stroke(gradient, lineWidth: Self.borderWidth * 1.4).blur(radius: 2.5)
            Capsule().strokeBorder(gradient, lineWidth: Self.borderWidth * 0.8)
        }
        .opacity(glowOpacity * Self.glowPeakOpacity)
        .allowsHitTesting(false)
    }

    private static let glowPeakOpacity: Double = 0.5

    private func playGlow() {
        glowTask?.cancel()
        glowTask = Task { @MainActor in
            withAnimation(.linear(duration: 2).repeatForever(autoreverses: false)) {
                gradientRotation = 360
            }
            withAnimation(.easeOut(duration: 0.45)) { glowOpacity = 1 }

            guard (try? await Task.sleep(for: .seconds(2))) != nil else { return }
            withAnimation(.easeInOut(duration: 0.9)) { glowOpacity = 0 }

            guard (try? await Task.sleep(for: .seconds(0.9))) != nil else { return }
            // Replace the repeating spin so it isn't left running behind an invisible glow.
            withAnimation(.linear(duration: 0)) { gradientRotation = 0 }
        }
    }
}

#Preview {
    VStack(spacing: 12) {
        TagCapsule(tag: ExpenseTag.dining)
        TagCapsule(tag: ExpenseTag.dining, aiSuggested: true)
        TagCapsule(tag: ExpenseTag.dining, isSelected: false)
    }
}
