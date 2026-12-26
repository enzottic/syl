import SageKit
import SwiftUI

struct SplitSharePage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let split: ExpenseSplit
    @Binding var selection: ExpenseSplit.Share?

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Text("Which share is yours?")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(split.summary)
                    .font(.subheadline)
                    .foregroundStyle(DashboardCardStyle.secondary)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)

            VStack(spacing: 10) {
                ForEach(split.shares, content: shareButton)
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: selection)
            .sensoryFeedback(.selection, trigger: selection)
        }
    }

    private func shareButton(_ share: ExpenseSplit.Share) -> some View {
        let isSelected = selection == share
        let shape = RoundedRectangle(cornerRadius: 18)
        let name = share.name.plainText
        return Button {
            selection = share
        } label: {
            HStack(spacing: 12) {
                Text(name.prefix(1).localizedUppercase)
                    .font(DashboardCardStyle.row)
                    .foregroundStyle(Color.sageTint)
                    .minimumScaleFactor(0.3)
                    .frame(width: 36, height: 36)
                    .background(Color.sage.opacity(0.25), in: .circle)
                    .accessibilityHidden(true)
                details {
                    Text(name)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(split.currencyString(share.amount))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .layoutPriority(1)
                }
                .font(.headline)
                .foregroundStyle(.primary)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.sageTint : .secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 64)
            .background(isSelected ? Color.cardBackground.mix(with: .sage, by: 0.14) : .cardBackground, in: shape)
            .overlay { if isSelected { shape.strokeBorder(Color.sageTint, lineWidth: 1.5) } }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("split-share-button")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
    }

    private var details: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
    }
}
