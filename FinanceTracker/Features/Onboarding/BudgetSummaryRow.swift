import SwiftUI
import SageKit

struct BudgetSummaryRow: View {
    let title: LocalizedStringKey
    let icon: String
    let percentage: Double
    let showsPercentage: Bool
    let income: Double
    let currencyCode: String

    var body: some View {
        let amount = income * percentage / 100
        let value = amount == amount.rounded()
            ? amount.currencyStringRounded(code: currencyCode)
            : amount.currencyString(code: currencyCode)
        let share = (percentage / 100).formatted(.percent.precision(.fractionLength(0)))
        let label = HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.body.weight(.medium))
                .layoutPriority(1)
            if showsPercentage {
                Text(share)
                    .font(.subheadline)
                    .foregroundStyle(OnboardingBackground.secondaryLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        let figure = Text(value)
            .font(.title3.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .textSelection(.enabled)

        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(.sageTint)
                .frame(width: 26)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    label
                    Spacer(minLength: 0)
                    figure
                }
                VStack(alignment: .leading, spacing: 4) {
                    label
                    figure
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .monospacedDigit()
        .padding(.vertical, 8)
        .frame(minHeight: 56)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(share), \(value)")
    }
}
