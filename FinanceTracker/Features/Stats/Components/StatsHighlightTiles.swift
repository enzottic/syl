import SwiftUI
import SageKit

/// The Insights card's observations as a row of figures, for wide screens.
/// Like Insights, these describe recorded spending only and make no forecasts.
struct StatsHighlightTiles: View {
    @Environment(AppConfiguration.self) private var config

    let summary: SpendingMonthSummary
    let month: Date
    let isCurrentMonth: Bool
    /// When a category is filtered, the last tile measures against that category's budget.
    let category: ExpenseCategory?

    private var code: String { config.ledgerCurrencyCode }

    var body: some View {
        HStack(spacing: 16) {
            lastMonthTile
            dailyAverageTile
            largestExpenseTile
            remainingTile
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("stats-highlight-tiles")
    }

    private var lastMonthTile: some View {
        let previousMonth = Calendar.current.date(byAdding: .month, value: -1, to: month) ?? month
        let monthName = previousMonth.formatted(.dateTime.month(.wide))
        let point = isCurrentMonth ? "this point in \(monthName)" : monthName
        guard summary.previousTotal > 0 else {
            return tile("Last month", icon: "equal", value: "—", detail: "No spending in \(monthName)")
        }
        let change = (summary.total - summary.previousTotal) / summary.previousTotal
        let percent = change.formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false)))
        let detail: LocalizedStringKey = change == 0 ? "Same as \(point)"
            : change > 0 ? "More than \(point)" : "Less than \(point)"
        return tile("Last month", icon: "equal", value: percent, detail: detail)
    }

    private var dailyAverageTile: some View {
        let average = summary.total / Double(max(1, summary.days.count))
        return tile("Daily average", icon: "chart.bar", value: summary.expenses.isEmpty ? "—" : average.currencyString(code: code),
                    detail: isCurrentMonth ? "Per day so far" : "Per day")
    }

    private var largestExpenseTile: some View {
        guard let largest = summary.expenses.max(by: { $0.amount < $1.amount }), largest.amount > 0 else {
            return tile("Largest expense", icon: "receipt", value: "—", detail: "No expenses yet")
        }
        let date = largest.date.formatted(.dateTime.month(.abbreviated).day())
        return tile("Largest expense", icon: "receipt", value: largest.amount.currencyString(code: code),
                    detail: "\(largest.name) · \(date)")
    }

    private var remainingTile: some View {
        let title: LocalizedStringKey
        let limit: Double
        switch category {
        case .needs?: (title, limit) = ("Left of Needs budget", config.needsBudget)
        case .wants?: (title, limit) = ("Left of Wants budget", config.wantsBudget)
        case .savings?: (title, limit) = ("Left of Savings target", config.savingsBudget)
        default: (title, limit) = ("Left of income", Double(config.totalMonthlyIncome))
        }
        guard limit > 0 else {
            return tile(title, icon: "wallet.bifold", value: "—",
                        detail: category == nil ? Text("Add your income in Settings") : Text("No budget set"))
        }
        let remaining = limit - summary.total
        let detail = isCurrentMonth
            ? Text("After ^[\(summary.days.count) day](inflect: true)")
            : Text("At month end")
        return tile(title, icon: "wallet.bifold",
                    value: remaining < 0 ? "−\((-remaining).currencyString(code: code))" : remaining.currencyString(code: code),
                    detail: detail, isWarning: remaining < 0 && category != .savings)
    }

    private func tile(_ title: LocalizedStringKey, icon: String, value: String, detail: LocalizedStringKey,
                      isWarning: Bool = false) -> some View {
        tile(title, icon: icon, value: value, detail: Text(detail), isWarning: isWarning)
    }

    private func tile(_ title: LocalizedStringKey, icon: String, value: String, detail: Text,
                      isWarning: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.title2.bold())
                .monospacedDigit()
                .foregroundStyle(isWarning ? .red : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            detail
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.cardBackground, in: .rect(cornerRadius: 15))
        .accessibilityElement(children: .combine)
    }
}
