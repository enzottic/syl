import SwiftUI
import SageKit

struct CategoryUtilizationWidget: View {
    @Environment(AppRouter.self) private var appRouter
    @Environment(AppConfiguration.self) private var config
    @Environment(\.categoryColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expandedCategory: ExpenseCategory?
    let month: Date
    let totals: SpendingTotals

    var body: some View {
        let income = config.totalMonthlyIncome
        let monthly = Text("\(income.currencyString(code: config.ledgerCurrencyCode)) monthly")
        Section {
            VStack(alignment: .leading, spacing: 10) {
                DashboardCardHeader(title: DashboardWidget.categories.title,
                                    detail: income > 0 ? monthly : Text("No budget set"))
                ForEach(ExpenseCategory.allCases, id: \.self) { category in
                    row(category)
                }
            }
            .fontDesign(.rounded)
            .monospacedDigit()
            .buttonStyle(.plain)
            .onChange(of: month) { expandedCategory = nil }
        }
    }

    private func row(_ category: ExpenseCategory) -> some View {
        let spent = totals[category]
        let budget = config.budget.amount(for: category)
        let status = BudgetStatus(spent: spent, budget: budget, goal: category.budgetGoal)
        let utilization = status.hasBudget ? spent / budget : 0
        let code = config.ledgerCurrencyCode
        let expanded = expandedCategory == category
        let color = category.color(in: colors)
        let amounts = status.hasBudget
            ? Text("\(spent.budgetCurrencyString(code: code)) of \(budget.budgetCurrencyString(code: code))")
            : Text(spent.budgetCurrencyString(code: code))
        let statusLabel = statusText(status, code: code)

        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.22)) {
                    expandedCategory = expanded ? nil : category
                }
            } label: {
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        rowLabel(category, amounts: amounts, status: status)
                        Image(systemName: expanded ? "chevron.down" : "chevron.forward")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    ProgressView(value: min(max(utilization, 0), 1))
                        .tint(status.isOverBudget ? .red : color)
                        .controlSize(.large)
                        .animation(reduceMotion ? nil : .dashboardProgress, value: utilization)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .accessibilityIdentifier("dashboard-category-\(category.rawValue)")
            .accessibilityValue(statusLabel)
            .accessibilityHint(expanded ? "Hide budget details" : "Show budget details")

            if expanded {
                Button {
                    appRouter.homePath.append(.categoryDetail(category, month))
                } label: {
                    HStack {
                        let share = utilization.formatted(.percent.precision(.fractionLength(0)))
                        let progress = category == .savings ? Text("\(share) saved") : Text("\(share) used")
                        let summary = status.hasBudget ? Text("\(statusLabel) · \(progress)") : statusLabel
                        summary.foregroundStyle(status.isOverBudget ? .red : DaylightBackground.secondaryLabel)
                        Spacer()
                        Text("Details").fontWeight(.semibold).foregroundStyle(.sageTint)
                    }
                    .font(.footnote)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .accessibilityIdentifier("dashboard-category-details-\(category.rawValue)")
            }
        }
    }

    private func rowLabel(_ category: ExpenseCategory, amounts: Text, status: BudgetStatus) -> some View {
        let symbol = switch category {
        case .needs: "house"
        case .wants: "heart"
        case .savings: "leaf"
        @unknown default: "circle"
        }
        let name = HStack(spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(category.color(in: colors))
                .accessibilityHidden(true)
            Text(category.rawValue).fontWeight(.semibold)
        }
        let value = amounts.font(.subheadline).foregroundStyle(status.isOverBudget ? .red : DaylightBackground.secondaryLabel)
        return ViewThatFits(in: .horizontal) {
            HStack {
                name
                Spacer()
                value
            }
            VStack(alignment: .leading, spacing: 4) {
                name
                value
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func statusText(_ status: BudgetStatus, code: String) -> Text {
        switch status {
        case .noBudget: Text("No budget set")
        case .noTarget: Text("No savings target")
        case .underBudget(let remaining): Text("\(remaining.budgetCurrencyString(code: code)) left")
        case .overBudget(let amount): Text("\(amount.budgetCurrencyString(code: code)) over")
        case .belowTarget(let remaining): Text("\(remaining.budgetCurrencyString(code: code)) to target")
        case .targetReached: Text("Target reached")
        }
    }
}

#Preview {
    List {
        CategoryUtilizationWidget(month: .now, totals: SpendingTotals([.example]))
    }
    .environmentInjection()
}
