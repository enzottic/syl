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
        DashboardCardHeader(.categories, detail: budgetSummary)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(ExpenseCategory.allCases, id: \.self) { category in
                row(category)
            }
        }
        .buttonStyle(.plain)
        .onChange(of: month) { expandedCategory = nil }
    }

    private var budgetSummary: Text {
        let income = Double(config.totalMonthlyIncome)
        guard income > 0 else { return Text("No budget set") }
        let share = (totals.total / income).formatted(.percent.precision(.fractionLength(0)))
        return Text("\(share) used")
    }

    private func row(_ category: ExpenseCategory) -> some View {
        let spent = totals[category]
        let budget = config.budget.amount(for: category)
        let status = BudgetStatus(spent: spent, budget: budget, goal: category.budgetGoal)
        let utilization = status.hasBudget ? spent / budget : 0
        let code = config.ledgerCurrencyCode
        let expanded = expandedCategory == category
        let color = category.color(in: colors)
        let tint = status.isOverBudget ? DashboardCardStyle.warning : color
        let value = Text(spent.budgetCurrencyString(code: code))
            .font(DashboardCardStyle.amount)
            .foregroundStyle(status.isOverBudget ? DashboardCardStyle.warning : DashboardCardStyle.label)
        let amounts = status.hasBudget
            ? Text("\(value) of \(budget.budgetCurrencyString(code: code))")
                .font(DashboardCardStyle.detail.monospacedDigit())
                .foregroundStyle(DashboardCardStyle.secondary)
            : value
        let statusLabel = statusText(status, code: code)

        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.22)) {
                    expandedCategory = expanded ? nil : category
                }
            } label: {
                DashboardRow(glyph: .symbol(category.symbolName), color: color) {
                    VStack(alignment: .leading, spacing: 8) {
                        DashboardPair {
                            HStack(spacing: 4) {
                                Text(category.rawValue).font(DashboardCardStyle.row)
                                Image(systemName: expanded ? "chevron.down" : "chevron.forward")
                                    .font(DashboardCardStyle.axis)
                                    .foregroundStyle(DashboardCardStyle.secondary)
                                    .accessibilityHidden(true)
                            }
                        } trailing: {
                            amounts
                        }
                        progressBar(utilization, tint: tint)
                        if status.isOverBudget && !expanded {
                            statusLabel.font(DashboardCardStyle.action)
                                .foregroundStyle(DashboardCardStyle.warning)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .contentShape(.rect)
            }
            .accessibilityIdentifier("dashboard-category-\(category.rawValue)")
            .accessibilityValue(statusLabel)
            .accessibilityHint(expanded ? "Hide budget details" : "Show budget details")

            if expanded {
                Button {
                    appRouter.homePath.append(.categoryDetail(category, month))
                } label: {
                    DashboardPair {
                        let share = utilization.formatted(.percent.precision(.fractionLength(0)))
                        let progress = category == .savings ? Text("\(share) saved") : Text("\(share) used")
                        let summary = status.hasBudget ? Text("\(statusLabel) · \(progress)") : statusLabel
                        summary.font(DashboardCardStyle.detail)
                            .foregroundStyle(status.isOverBudget ? DashboardCardStyle.warning : DashboardCardStyle.secondary)
                    } trailing: {
                        Text("Details").font(DashboardCardStyle.action).foregroundStyle(.sageTint)
                    }
                    .padding(.leading, DashboardCardStyle.tileSize + DashboardCardStyle.spacing)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .accessibilityIdentifier("dashboard-category-details-\(category.rawValue)")
            }
        }
    }

    private func progressBar(_ utilization: Double, tint: Color) -> some View {
        GeometryReader { proxy in
            Capsule()
                .fill(tint)
                .frame(width: proxy.size.width * min(max(utilization, 0), 1))
                .animation(reduceMotion ? nil : .dashboardProgress, value: utilization)
        }
        .frame(height: 6)
        .background(tint.opacity(0.16), in: .capsule)
        .accessibilityHidden(true)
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
