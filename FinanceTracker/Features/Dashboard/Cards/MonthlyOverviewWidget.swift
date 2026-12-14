import SwiftUI
import SageKit

struct MonthlyOverviewWidget: View {
    @Environment(AppConfiguration.self) private var config
    let totalSpent: Double
    let change: Double?

    private var totalBudget: Double { Double(config.totalMonthlyIncome) }

    private var totalUtilization: Double {
        totalBudget == 0 ? 0 : totalSpent / totalBudget
    }

    private var status: BudgetStatus { BudgetStatus(spent: totalSpent, budget: totalBudget) }

    var body: some View {
        Section {
            VStack(spacing: 12) {
                ArcProgressGauge(progress: totalUtilization, tint: status.isOverBudget ? .red : .sage) {
                    gaugeLabel
                }
                .frame(maxWidth: 420)
                .frame(maxWidth: .infinity)
                .padding(.top, 12)

                HStack {
                    statusText
                        .font(.subheadline)
                        .foregroundStyle(status.isOverBudget ? .red : .secondary)

                    Spacer()

                    if let change {
                        trendPill(change: change)
                    }
                }
            }
        }
    }

    private var statusText: Text {
        let code = config.ledgerCurrencyCode
        return switch status {
        case .overBudget(let amount): Text("\(amount.currencyString(code: code)) over")
        case .underBudget(let remaining): Text("\(remaining.currencyString(code: code)) remaining")
        // The total is a spending limit, so the savings-target statuses don't occur.
        case .noBudget, .noTarget, .belowTarget, .targetReached: Text("No budget set")
        }
    }

    private var gaugeLabel: some View {
        VStack(spacing: 2) {
            Text("Total Spent")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            
            Text(totalSpent.currencyString(code: config.ledgerCurrencyCode))
                .font(.largeTitle)
                .fontWeight(.bold)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private func trendPill(change: Double) -> some View {
        let isSpendingMore = change > 0
        let trendColor: Color = isSpendingMore ? .red : .green
        return HStack(spacing: 4) {
            Image(systemName: isSpendingMore ? "arrow.up.right" : "arrow.down.right")
                .foregroundStyle(trendColor)
            Text("\((abs(change)).formatted(.percent.precision(.fractionLength(0)))) vs last month")
        }
        .font(.caption)
        .fontWeight(.medium)
        .foregroundStyle(.primary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(trendColor.opacity(0.12), in: .capsule)
    }
}

#Preview {
    MonthlyOverviewWidget(totalSpent: 1200, change: -0.12)
        .environmentInjection()
}
