import SwiftUI
import WidgetKit
import SageKit

struct MonthlySummaryEntryView: View {
    @Environment(\.widgetFamily) var family
    @Environment(\.categoryColors) private var categoryColors
    let entry: MonthlySummaryEntry

    /// Income is the overall budget, so the total only turns red once income is set and exceeded.
    var isOverBudget: Bool { BudgetStatus(spent: entry.totalSpent, budget: Double(entry.totalIncome)).isOverBudget }

    var body: some View {
        switch family {
        case .systemSmall: smallBody
        case .systemMedium: mediumBody
        default: largeBody
        }
    }

    // MARK: - Small: spending + compact category bars

    var smallBody: some View {
        VStack(alignment: .leading, spacing: 5) {
            spendingHeader(monthFont: .caption2, amountFont: .title3, spentFont: .caption, verticalSpacing: 1, horizontalSpacing: nil)

            VStack(spacing: 6) {
                compactCategoryRow(.needs, spent: entry.needsSpent, budget: entry.needsBudget)
                compactCategoryRow(.wants, spent: entry.wantsSpent, budget: entry.wantsBudget)
                compactCategoryRow(.savings, spent: entry.savingsSpent, budget: entry.savingsBudget)
            }
        }
    }

    func compactCategoryRow(_ category: ExpenseCategory, spent: Double, budget: Double) -> some View {
        let name = category.rawValue
        let color = category.color(in: categoryColors)
        let utilization = budget > 0 ? spent / budget : 0
        let status = BudgetStatus(spent: spent, budget: budget, goal: category.budgetGoal)
        let isOverBudget = status.isOverBudget

        return VStack(spacing: 3) {
            HStack {
                Text(name)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(status.hasBudget ? utilization.formatted(.percent.precision(.fractionLength(0))) : entry.description(of: status))
                    .font(.caption2)
                    .fontWeight(.medium)
                    .foregroundStyle(isOverBudget ? .red : .primary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(color.opacity(0.15))
                        .frame(height: 4)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(isOverBudget ? .red : color)
                        .frame(width: geo.size.width * min(max(utilization, 0), 1), height: 4)
                }
            }
            .frame(height: 4)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(categoryAccessibilityValue(spent: spent, budget: budget, status: status))
    }

    // MARK: - Medium/Large: header + full category rows

    var mediumBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                spendingHeader(monthFont: .caption, amountFont: .title2)
                Spacer()
            }

            VStack(spacing: 8) {
                fullCategoryRow(.needs, spent: entry.needsSpent, budget: entry.needsBudget)
                fullCategoryRow(.wants, spent: entry.wantsSpent, budget: entry.wantsBudget)
                fullCategoryRow(.savings, spent: entry.savingsSpent, budget: entry.savingsBudget)
            }
        }
    }

    var largeBody: some View {
        VStack(alignment: .leading) {
            spendingHeader(monthFont: .subheadline, amountFont: .title)

            Spacer()

            VStack(spacing: 10) {
                fullCategoryRow(.needs, spent: entry.needsSpent, budget: entry.needsBudget)
                fullCategoryRow(.wants, spent: entry.wantsSpent, budget: entry.wantsBudget)
                fullCategoryRow(.savings, spent: entry.savingsSpent, budget: entry.savingsBudget)
            }

            Spacer()

            VStack(alignment: .leading, spacing: 6) {
                Text("Recent Expenses")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ForEach(entry.recentExpenses.prefix(3)) { expense in
                    RecentExpenseRow(expense: expense, entry: entry)
                }
            }
        }
    }

    private func spendingHeader(
        monthFont: Font,
        amountFont: Font,
        spentFont: Font? = nil,
        verticalSpacing: CGFloat = 2,
        horizontalSpacing: CGFloat? = 4
    ) -> some View {
        VStack(alignment: .leading, spacing: verticalSpacing) {
            Text(entry.date.formatted(.dateTime.month(.wide).year()))
                .font(monthFont)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: horizontalSpacing) {
                Text(entry.currencyString(entry.totalSpent))
                    .font(amountFont)
                    .fontWeight(.black)
                    .foregroundStyle(isOverBudget ? .red : .primary)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text("spent")
                    .font(spentFont)
                    .fixedSize()
            }
        }
    }

    func fullCategoryRow(_ category: ExpenseCategory, spent: Double, budget: Double) -> some View {
        let name = category.rawValue
        let color = category.color(in: categoryColors)
        let utilization = budget > 0 ? spent / budget : 0
        let status = BudgetStatus(spent: spent, budget: budget, goal: category.budgetGoal)
        let isOverBudget = status.isOverBudget
        return VStack(spacing: 4) {
            HStack {
                Text(isOverBudget ? "\(name) (over)" : name)
                    .font(.caption)
                    .foregroundStyle(isOverBudget ? .red : .secondary)
                    .layoutPriority(-1)
                Spacer()
                Text(entry.currencyString(spent))
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(isOverBudget ? .red : .primary)
                Text(status.hasBudget ? "/ \(entry.currencyString(budget))" : entry.description(of: status))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            ProgressView(value: min(max(utilization, 0), 1), total: 1)
                .tint(isOverBudget ? .red : color)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(categoryAccessibilityValue(spent: spent, budget: budget, status: status))
    }

    func categoryAccessibilityValue(spent: Double, budget: Double, status: BudgetStatus) -> String {
        "\(entry.currencyString(spent)) spent, budget \(entry.currencyString(budget)), \(entry.description(of: status))"
    }
}

struct MonthlySummaryWidget: Widget {
    let kind: String = "SageMonthlySummaryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MonthlySummaryProvider()) { entry in
            WidgetEntryContainer(entry: entry) {
                MonthlySummaryEntryView(entry: entry)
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
