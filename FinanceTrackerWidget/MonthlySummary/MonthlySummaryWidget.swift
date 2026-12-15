import SwiftUI
import WidgetKit
import SageKit

struct MonthlySummaryEntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.categoryColors) private var categoryColors
    let entry: MonthlySummaryEntry
    let month: ExpenseStore.MonthlySnapshot

    private var small: Bool { family == .systemSmall }
    private var large: Bool { family == .systemLarge }

    var body: some View {
        VStack(alignment: .leading, spacing: small ? 5 : 8) {
            VStack(alignment: .leading, spacing: small ? 1 : 2) {
                Text(entry.date.formatted(.dateTime.month(.wide).year()))
                    .font(small ? .caption2 : large ? .subheadline : .caption)
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(entry.currencyString(month.spent.total))
                        .font(small ? .title3 : large ? .title : .title2)
                        .fontWeight(.black)
                        .foregroundStyle(month.status(for: nil).isOverBudget ? .red : .primary)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    Text("spent")
                        .font(small ? .caption : .body)
                        .fixedSize()
                }
            }

            if large { Spacer() }
            VStack(spacing: small ? 6 : large ? 10 : 8) {
                ForEach(ExpenseCategory.allCases, id: \.self) { category in
                    categoryRow(category)
                }
            }
            if large {
                Spacer()
                VStack(alignment: .leading, spacing: 6) {
                    Text("Recent Expenses")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    ForEach(month.recentExpenses.prefix(3)) { expense in
                        RecentExpenseRow(expense: expense, entry: entry)
                    }
                }
            }
        }
    }

    private func categoryRow(_ category: ExpenseCategory) -> some View {
        let spent = month.spent[category]
        let budget = month.budget.amount(for: category)
        let status = month.status(for: category)
        let utilization = budget > 0 ? spent / budget : 0
        let name = category.rawValue

        return VStack(spacing: small ? 3 : 4) {
            HStack {
                Text(!small && status.isOverBudget ? "\(name) (over)" : name)
                    .foregroundStyle(!small && status.isOverBudget ? .red : .secondary)
                    .layoutPriority(-1)
                Spacer()
                if small {
                    Text(status.hasBudget ? utilization.formatted(.percent.precision(.fractionLength(0))) : entry.description(of: status))
                        .fontWeight(.medium)
                        .foregroundStyle(status.isOverBudget ? .red : .primary)
                } else {
                    Text(entry.currencyString(spent))
                        .fontWeight(.medium)
                        .foregroundStyle(status.isOverBudget ? .red : .primary)
                    Text(status.hasBudget ? "/ \(entry.currencyString(budget))" : entry.description(of: status))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .font(small ? .caption2 : .caption)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            ProgressView(value: min(max(utilization, 0), 1))
                .tint(status.isOverBudget ? .red : category.color(in: categoryColors))
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue("\(entry.currencyString(spent)) spent, budget \(entry.currencyString(budget)), \(entry.description(of: status))")
    }
}

struct MonthlySummaryWidget: Widget {
    let kind = "SageMonthlySummaryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SpendingTimeline(preview: MonthlySummaryEntry.preview, load: MonthlySummaryEntry.load)) { entry in
            WidgetEntryContainer(entry: entry) {
                if let month = entry.month { MonthlySummaryEntryView(entry: entry, month: month) }
            }
        }
        .configurationDisplayName("Monthly Category Overview")
        .description(Text("View spending across all budget categories"))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

#Preview("Small", as: .systemSmall) {
    MonthlySummaryWidget()
} timeline: {
    MonthlySummaryEntry.preview
    MonthlySummaryEntry.noIncomePreview
}

#Preview("Medium", as: .systemMedium) {
    MonthlySummaryWidget()
} timeline: {
    MonthlySummaryEntry.preview
    MonthlySummaryEntry.noIncomePreview
}

#Preview("Large", as: .systemLarge) {
    MonthlySummaryWidget()
} timeline: {
    MonthlySummaryEntry.preview
    MonthlySummaryEntry.noIncomePreview
}
