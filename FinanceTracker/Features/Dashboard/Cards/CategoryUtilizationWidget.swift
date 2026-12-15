import SwiftUI
import SageKit

struct CategoryUtilizationWidget: View {
    @Environment(AppRouter.self) private var appRouter
    @Environment(AppConfiguration.self) private var config
    @Environment(\.categoryColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let month: Date
    let totals: SpendingTotals
    let grid: Bool

    var body: some View {
        if grid {
            VStack(spacing: 12) {
                ForEach(ExpenseCategory.allCases, id: \.self) { category in
                    row(category)
                        .padding(16)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: DashboardCardStyle.cornerRadius))
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("dashboard-category-\(category.rawValue)")
                }
            }
        } else {
            ForEach(ExpenseCategory.allCases, id: \.self) { category in
                Section { row(category) }
            }
        }
    }

    private func row(_ category: ExpenseCategory) -> some View {
        let spent = totals[category]
        let budget = config.budget.amount(for: category)
        let status = BudgetStatus(spent: spent, budget: budget, goal: category.budgetGoal)
        let utilization = budget > 0 ? spent / budget : 0
        let code = config.ledgerCurrencyCode
        return Button {
            appRouter.homePath.append(.categoryDetail(category, month))
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(category.rawValue).fontWeight(.bold)
                    Spacer()
                    Text(utilization.formatted(.percent.precision(.fractionLength(0))))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                ProgressView(value: min(max(utilization, 0), 1))
                    .tint(status.isOverBudget ? .red : category.color(in: colors))
                    .animation(reduceMotion ? nil : .dashboardProgress, value: utilization)
                    .accessibilityHidden(true)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) {
                        amounts(spent: spent, budget: budget, status: status, code: code)
                        Spacer()
                        statusText(status, code: code)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 4) {
                        amounts(spent: spent, budget: budget, status: status, code: code)
                        statusText(status, code: code)
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowSeparator(.hidden)
    }

    @ViewBuilder
    private func amounts(spent: Double, budget: Double, status: BudgetStatus, code: String) -> some View {
        Text(spent.currencyString(code: code))
            .fontWeight(.semibold)
            .foregroundStyle(status.isOverBudget ? .red : .primary)
        Text("of \(budget.currencyString(code: code))").foregroundStyle(.secondary)
    }

    private func statusText(_ status: BudgetStatus, code: String) -> some View {
        let text: Text = switch status {
        case .noBudget: Text("No budget set")
        case .noTarget: Text("No savings target")
        case .underBudget(let remaining): Text("\(remaining.currencyString(code: code)) left")
        case .overBudget(let amount): Text("\(amount.currencyString(code: code)) over")
        case .belowTarget(let remaining): Text("\(remaining.currencyString(code: code)) to target")
        case .targetReached: Text("Target reached")
        }
        return text.font(.caption).foregroundStyle(status.isOverBudget ? .red : .secondary)
    }
}

#Preview {
    List {
        CategoryUtilizationWidget(month: .now, totals: SpendingTotals([.example]), grid: false)
    }
    .environmentInjection()
}
