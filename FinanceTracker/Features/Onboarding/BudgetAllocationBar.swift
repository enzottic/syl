import SwiftUI
import SageKit

struct BudgetAllocationBar: View {
    @Environment(\.categoryColors) private var categoryColors
    @Binding var needsPercent: Double
    @Binding var wantsPercent: Double
    let showsPercentages: Bool

    private let barHeight: CGFloat = 88

    private var secondBoundary: Double { needsPercent + wantsPercent }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    segment(needsPercent, color: categoryColors.needs, width: geometry.size.width, padding: .trailing)
                    segment(wantsPercent, color: categoryColors.wants, width: geometry.size.width, padding: .horizontal)
                    segment(100 - secondBoundary, color: categoryColors.savings, width: geometry.size.width, padding: .leading)
                }
                .background(Color.cardBackground)
                .clipShape(.rect(cornerRadius: 22))
                .accessibilityHidden(true)

                divider(first: true, width: geometry.size.width)
                divider(first: false, width: geometry.size.width)
            }
        }
        .frame(height: barHeight)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding-allocation-bar")
        .sensoryFeedback(.selection, trigger: needsPercent)
        .sensoryFeedback(.selection, trigger: secondBoundary)
    }

    private func segment(_ percentage: Double, color: Color, width: CGFloat, padding: Edge.Set) -> some View {
        color.opacity(0.33)
            .frame(width: width * percentage / 100, height: barHeight)
            .overlay {
                if showsPercentages {
                    Text(percentage / 100, format: .percent.precision(.fractionLength(0)))
                        .font(.title3.bold())
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .padding(padding, 14)
                }
            }
    }

    private func divider(first: Bool, width: CGFloat) -> some View {
        let boundary = first ? needsPercent : secondBoundary
        // Keep the full grab targets inside the bar, including at 0% and 100%.
        let firstX = min(max(width * needsPercent / 100, 22), width - 22)
        let secondX = min(max(width * secondBoundary / 100, 22), width - 22)
        // Separate the grab targets when Wants is narrow or zero so both remain reachable.
        let crowded = secondX - firstX < 44
        let targetHeight = crowded ? barHeight / 2 : barHeight
        let y = crowded ? barHeight * (first ? 0.25 : 0.75) : barHeight / 2

        return Image(systemName: "chevron.left.chevron.right")
            .font(.system(size: 11, weight: .bold))
            .frame(width: 24, height: crowded ? 32 : 40)
            .background(Color.cardBackground, in: .capsule)
            .overlay { Capsule().strokeBorder(Color.primary.opacity(0.1)) }
            .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
            .frame(width: 44, height: targetHeight)
            .contentShape(.rect)
            .modifier(BoundaryDrag(boundary: boundary, width: width) { updateBoundary($0, first: first) })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(first ? "Needs and Wants divider" : "Wants and Savings divider")
            .accessibilityValue(first
                ? "Needs \((needsPercent / 100).formatted(.percent.precision(.fractionLength(0)))), Wants \((wantsPercent / 100).formatted(.percent.precision(.fractionLength(0))))"
                : "Wants \((wantsPercent / 100).formatted(.percent.precision(.fractionLength(0)))), Savings \(((100 - secondBoundary) / 100).formatted(.percent.precision(.fractionLength(0))))")
            .accessibilityHint("Swipe up or down to move the divider in five percent steps")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: updateBoundary(boundary + 5, first: first)
                case .decrement: updateBoundary(boundary - 5, first: first)
                @unknown default: break
                }
            }
            .accessibilityIdentifier(first ? "onboarding-needs-divider" : "onboarding-savings-divider")
            .position(x: first ? firstX : secondX, y: y)
    }

    private func updateBoundary(_ percentage: Double, first: Bool) {
        let snapped = (percentage / 5).rounded() * 5
        if first {
            let total = secondBoundary
            let needs = min(max(snapped, 0), total)
            needsPercent = needs
            wantsPercent = total - needs
        } else {
            wantsPercent = min(max(snapped, needsPercent), 100) - needsPercent
        }
    }
}

/// Each divider tracks its own drag, so both can move at once.
private struct BoundaryDrag: ViewModifier {
    let boundary: Double
    let width: CGFloat
    let onMove: (Double) -> Void

    @State private var dragStart: Double?
    @GestureState private var isDragging = false

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(
                DragGesture(minimumDistance: 15, coordinateSpace: .global)
                    .updating($isDragging) { _, state, _ in state = true }
                    .onChanged { value in
                        guard width > 0 else { return }
                        if dragStart == nil {
                            guard abs(value.translation.width) > abs(value.translation.height) else { return }
                            dragStart = boundary
                        }
                        onMove((dragStart ?? boundary) + value.translation.width / width * 100)
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .onChange(of: isDragging) { _, dragging in
                if !dragging { dragStart = nil }
            }
    }
}
