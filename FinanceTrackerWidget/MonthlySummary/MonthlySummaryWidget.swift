import SwiftUI
import WidgetKit
import SageKit

struct BudgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MonthlySummaryEntry
    let month: ExpenseStore.MonthlySnapshot

    var body: some View {
        VStack(spacing: 0) {
            if family == .systemLarge {
                Text(entry.date, format: .dateTime.month(.wide).year())
                    .font(DashboardCardStyle.action)
                BudgetGauge(month: month, code: entry.code)
            } else {
                WidgetHeader(widget: .categories, detail: family == .systemMedium ? share : nil)
            }
            ForEach(ExpenseCategory.allCases, id: \.self) { category in
                Spacer(minLength: 0)
                BudgetCategoryRow(category: category, month: month, code: entry.code)
            }
        }
    }

    private var share: Text {
        let budget = month.budget.amount(for: nil)
        guard budget > 0 else { return Text("No budget set") }
        return Text("\((month.spent.total / budget).formatted(.percent.precision(.fractionLength(0)))) used")
    }
}

/// The dashboard's arc gauge with the month's spending inside it.
struct BudgetGauge: View {
    @Environment(\.widgetFamily) private var family
    let month: ExpenseStore.MonthlySnapshot
    let code: String

    var body: some View {
        let small = family == .systemSmall
        let lineWidth: CGFloat = small ? 8 : 10
        let status = month.status(for: nil)
        let progress = status.hasBudget ? min(max(month.spent.total / month.budget.amount(for: nil), 0), 1) : 0
        ArcProgressGauge(progress: progress, tint: status.isOverBudget ? DashboardCardStyle.warning : .sageTint,
                         lineWidth: lineWidth)
            .widgetAccentable()
            .overlay(alignment: .bottom) {
                VStack(spacing: 0) {
                    Text("Spent")
                        .font(small ? .caption2.weight(.medium) : .subheadline.weight(.medium))
                    Text(month.spent.total.currencyStringRounded(code: code))
                        .font(.system(size: small ? 20 : 40, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(status.isOverBudget ? DashboardCardStyle.warning : DashboardCardStyle.label)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, small ? 30 : 46)
                .padding(.bottom, lineWidth * 1.4)
            }
            // Only the knob needs the space below the arc, and only near its ends.
            .padding(.bottom, -lineWidth)
            .frame(maxWidth: 250)
            .accessibilityElement(children: .combine)
    }
}

private struct BudgetCategoryRow: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.categoryColors) private var colors
    let category: ExpenseCategory
    let month: ExpenseStore.MonthlySnapshot
    let code: String

    var body: some View {
        let spent = month.spent[category]
        let budget = month.budget.amount(for: category)
        let status = month.status(for: category)
        let color = category.color(in: colors)
        let utilization = status.hasBudget ? spent / budget : 0
        let small = family == .systemSmall
        let large = family == .systemLarge

        HStack(spacing: small ? 8 : large ? DashboardCardStyle.spacing : 10) {
            DashboardRowIcon(glyph: .symbol(category.symbolName), color: color, compact: !large)
                .widgetAccentable()
            VStack(alignment: .leading, spacing: large ? 7 : 4) {
                HStack(spacing: 4) {
                    Text(category.rawValue)
                        .font(small ? DashboardCardStyle.action : DashboardCardStyle.row)
                    Spacer(minLength: 0)
                    if small {
                        Text(status.hasBudget ? utilization.formatted(.percent.precision(.fractionLength(0)))
                                              : spent.currencyStringRounded(code: code))
                            .font(DashboardCardStyle.action.monospacedDigit())
                            .foregroundStyle(status.isOverBudget ? DashboardCardStyle.warning : DashboardCardStyle.label)
                    } else {
                        amounts(spent: spent, budget: budget, status: status)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                WidgetBar(fraction: utilization, tint: status.isOverBudget ? DashboardCardStyle.warning : color,
                          height: small ? 5 : 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(category.rawValue)
        .accessibilityValue("\(spent.currencyString(code: code)) \(category == .savings ? "saved" : "spent"), budget \(budget.currencyString(code: code)), \(status.compactSummary(currencyCode: code))")
    }

    private func amounts(spent: Double, budget: Double, status: BudgetStatus) -> Text {
        let value = Text(spent.currencyStringRounded(code: code))
            .font(DashboardCardStyle.amount)
            .foregroundStyle(status.isOverBudget ? DashboardCardStyle.warning : DashboardCardStyle.label)
        guard status.hasBudget else { return value }
        let detail = status.isOverBudget
            ? Text(status.compactSummary(currencyCode: code)).foregroundStyle(DashboardCardStyle.warning)
            : Text("of \(budget.currencyStringRounded(code: code))").foregroundStyle(DashboardCardStyle.secondary)
        return Text("\(value) \(detail.font(.caption.weight(.medium).monospacedDigit()))")
    }
}

struct MonthlyOverviewEntryView: View {
    let entry: MonthlySummaryEntry
    let month: ExpenseStore.MonthlySnapshot

    var body: some View {
        let status = month.status(for: nil)
        VStack(spacing: 0) {
            Text(entry.date, format: .dateTime.month(.wide))
                .font(DashboardCardStyle.action)
            Spacer(minLength: 0)
            if status.hasBudget {
                BudgetGauge(month: month, code: entry.code)
            } else {
                Text("Spent").font(.caption.weight(.medium))
                Text(month.spent.total.currencyStringRounded(code: entry.code))
                    .font(.largeTitle.bold().monospacedDigit())
                    .minimumScaleFactor(0.5)
            }
            Spacer(minLength: 0)
            Text(status.compactSummary(currencyCode: entry.code))
                .font(DashboardCardStyle.action.monospacedDigit())
                .foregroundStyle(status.isOverBudget ? DashboardCardStyle.warning : DashboardCardStyle.label)
            if status.hasBudget {
                Text("of \(month.budget.amount(for: nil).currencyStringRounded(code: entry.code))")
                    .font(.caption2.weight(.medium).monospacedDigit())
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Keeps the kind of the former Monthly Category Overview so placed widgets update in place.
struct BudgetWidget: Widget {
    let kind = "SageMonthlySummaryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SpendingTimeline(preview: MonthlySummaryEntry.preview, load: MonthlySummaryEntry.load)) { entry in
            BudgetWidgetContent(entry: entry)
        }
        .configurationDisplayName("Budget")
        .description("See spending across your budget categories.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct BudgetWidgetContent: View {
    @Environment(\.widgetFamily) private var family
    let entry: MonthlySummaryEntry

    var body: some View {
        WidgetEntryContainer(entry: entry, showsSky: family == .systemLarge) {
            if let month = entry.month { BudgetEntryView(entry: entry, month: month) }
        }
    }
}

struct MonthlyOverviewWidget: Widget {
    let kind = "SageMonthlyOverviewWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SpendingTimeline(preview: MonthlySummaryEntry.preview, load: MonthlySummaryEntry.load)) { entry in
            WidgetEntryContainer(entry: entry, showsSky: true) {
                if let month = entry.month { MonthlyOverviewEntryView(entry: entry, month: month) }
            }
        }
        .configurationDisplayName("Monthly Overview")
        .description("See this month's spending against your budget.")
        .supportedFamilies([.systemSmall])
    }
}

#Preview("Overview", as: .systemSmall) {
    MonthlyOverviewWidget()
} timeline: {
    MonthlySummaryEntry.preview
    MonthlySummaryEntry.overBudgetPreview
    MonthlySummaryEntry.noIncomePreview
}

#Preview("Budget small", as: .systemSmall) {
    BudgetWidget()
} timeline: {
    MonthlySummaryEntry.preview
    MonthlySummaryEntry.noIncomePreview
}

#Preview("Budget medium", as: .systemMedium) {
    BudgetWidget()
} timeline: {
    MonthlySummaryEntry.preview
    MonthlySummaryEntry.overBudgetPreview
}

#Preview("Budget large", as: .systemLarge) {
    BudgetWidget()
} timeline: {
    MonthlySummaryEntry.preview
    MonthlySummaryEntry.noIncomePreview
}
