import SageKit
import SwiftUI

struct SpendingComparisonLink: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.dynamicTypeSize) private var typeSize
    let comparison: SpendingComparison

    var body: some View {
        NavigationLink(value: AppRoute.comparison(comparison.month)) {
            HStack(spacing: 12) {
                if !typeSize.isAccessibilitySize {
                    if comparison.change != nil {
                        ComparisonChart(comparison: comparison, compact: true)
                            .frame(width: 60, height: 34)
                    } else {
                        Image(systemName: "chart.xyaxis.line").foregroundStyle(.sageTint)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    headline.font(.subheadline.weight(.semibold))
                    if let row = comparison.highlight {
                        let amount = abs(row.change).budgetCurrencyString(code: config.ledgerCurrencyCode)
                        Text(row.change > 0 ? "\(row.label): \(amount) more" : "\(row.label): \(amount) less")
                            .font(.footnote)
                            .foregroundStyle(DaylightBackground.secondaryLabel)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .fontDesign(.rounded)
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(.cardBackground, in: .rect(cornerRadius: DashboardCardStyle.cornerRadius))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Show spending breakdown and history")
        .accessibilityIdentifier("dashboard-monthly-trend")
    }

    private var headline: Text {
        guard let change = comparison.change else { return Text("Spending breakdown and history") }
        let period = comparison.previousPeriod
        if change == 0 { return Text("Same as \(period)") }
        let amount = abs(change).budgetCurrencyString(code: config.ledgerCurrencyCode)
        return Text(change > 0 ? "\(amount) more than \(period)" : "\(amount) less than \(period)")
    }
}
