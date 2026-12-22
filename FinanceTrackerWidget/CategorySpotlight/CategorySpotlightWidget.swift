import SwiftUI
import WidgetKit
import SageKit

struct CategorySpotlightEntryView: View {
    @Environment(\.categoryColors) private var colors
    let entry: CategorySpotlightEntry

    var body: some View {
        let status = entry.status
        let isSavings = entry.category.budgetGoal == .target
        let color = entry.category.color(in: colors)
        let amountColor = status.isOverBudget ? DashboardCardStyle.warning : DashboardCardStyle.label
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                DashboardRowIcon(glyph: .symbol(entry.category.symbolName), color: color)
                    .widgetAccentable()
                Text(entry.category.rawValue).font(DashboardCardStyle.title)
            }
            Spacer(minLength: 0)
            Text(entry.spent.currencyStringRounded(code: entry.code))
                .font(DashboardCardStyle.total)
                .foregroundStyle(amountColor)
            if status.hasBudget {
                let budget = entry.budget.currencyStringRounded(code: entry.code)
                Text(isSavings ? "of \(budget) target" : "of \(budget)")
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(DashboardCardStyle.secondary)
                Spacer(minLength: 0)
                WidgetBar(fraction: entry.utilization, tint: status.isOverBudget ? DashboardCardStyle.warning : color)
            }
            Spacer(minLength: 0)
            Text(status.compactSummary(currencyCode: entry.code))
                .font(DashboardCardStyle.action.monospacedDigit())
                .foregroundStyle(amountColor)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.category.rawValue)
        .accessibilityValue("\(entry.currencyString(entry.spent)) \(isSavings ? "saved" : "spent"), budget \(entry.currencyString(entry.budget)), \(entry.description(of: status))")
    }
}

struct CategorySpotlightWidget: Widget {
    let kind: String = "SageCategorySpotlightWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: CategorySpotlightAppIntent.self, provider: CategorySpotlightProvider()) { entry in
            WidgetEntryContainer(entry: entry) {
                CategorySpotlightEntryView(entry: entry)
            }
        }
        .configurationDisplayName("Category Spotlight")
        .description(Text("Track spending for a specific budget category"))
        .supportedFamilies([.systemSmall])
    }
}

#Preview(as: .systemSmall) {
    CategorySpotlightWidget()
} timeline: {
    CategorySpotlightEntry.preview(category: .needs)
    CategorySpotlightEntry(date: .now, category: .needs, spent: 86.40, budget: 0, currencyCode: "USD")
    CategorySpotlightEntry(date: .now, category: .savings, spent: 1600, budget: 1400, currencyCode: "USD")
    CategorySpotlightEntry(date: .now, category: .wants, spent: 2400, budget: 2100, currencyCode: "USD")
}
