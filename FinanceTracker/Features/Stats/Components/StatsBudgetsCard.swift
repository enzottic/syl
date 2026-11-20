import SwiftUI
import SageKit

/// Each category's spending against its budget, shown beside the chart on wide screens.
/// Rows share the chart's category filter.
struct StatsBudgetsCard: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.categoryColors) private var categoryColors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let expenses: [Expense]
    let periodLabel: String
    let selectedCategory: ExpenseCategory?
    let onSelect: (ExpenseCategory) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .firstTextBaseline) {
                Text("Budgets").font(.headline)
                Spacer()
                Text(periodLabel).font(.subheadline).foregroundStyle(.secondary)
            }

            ForEach(ExpenseCategory.allCases, id: \.self) { category in
                row(category)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.cardBackground, in: .rect(cornerRadius: 15))
        .accessibilityIdentifier("stats-budgets-card")
    }

    private func budget(for category: ExpenseCategory) -> Double {
        switch category {
        case .needs: config.needsBudget
        case .wants: config.wantsBudget
        case .savings: config.savingsBudget
        @unknown default: 0
        }
    }

    private func row(_ category: ExpenseCategory) -> some View {
        let code = config.ledgerCurrencyCode
        let spent = expenses.filter { $0.category == category }.total
        let budget = budget(for: category)
        let status = BudgetStatus(spent: spent, budget: budget, goal: category.budgetGoal)
        let progress = budget > 0 ? spent / budget : 0
        let tint = status.isOverBudget ? Color.red : category.color(in: categoryColors)
        let isDimmed = selectedCategory != nil && selectedCategory != category

        return Button { onSelect(category) } label: {
            VStack(alignment: .leading, spacing: 8) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        name(category)
                        Spacer(minLength: 8)
                        amount(spent: spent, budget: budget, code: code)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        name(category)
                        amount(spent: spent, budget: budget, code: code)
                    }
                }

                ZStack(alignment: .leading) {
                    Capsule().fill(.secondary.opacity(0.2))
                    Capsule().fill(tint)
                        .scaleEffect(x: min(max(progress, 0), 1), anchor: .leading)
                        .animation(reduceMotion ? nil : .smooth, value: progress)
                }
                .frame(height: 8)

                statusText(status, progress: progress, code: code)
                    .font(.caption)
                    .foregroundStyle(status.isOverBudget ? .red : .secondary)
            }
            .opacity(isDimmed ? 0.45 : 1)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selectedCategory == category ? .isSelected : [])
        .accessibilityHint(selectedCategory == category ? "Show all categories" : "Filter by this category")
    }

    private func name(_ category: ExpenseCategory) -> some View {
        Text(category.rawValue)
    }

    private func amount(spent: Double, budget: Double, code: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(spent.currencyString(code: code)).fontWeight(.semibold).monospacedDigit()
            if budget > 0 {
                Text("of \(budget.currencyStringRounded(code: code))")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
    }

    private func statusText(_ status: BudgetStatus, progress: Double, code: String) -> Text {
        let percent = progress.formatted(.percent.precision(.fractionLength(0)))
        return switch status {
        case .noBudget: Text("No budget set")
        case .noTarget: Text("No savings target")
        case .underBudget: Text("\(percent) used")
        case .overBudget(let amount): Text("\(amount.currencyString(code: code)) over")
        case .belowTarget: Text("\(percent) of target")
        case .targetReached: Text("Target reached")
        }
    }
}
