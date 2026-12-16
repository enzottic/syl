import SwiftUI
import SageKit

struct DailySpendingDetails: View {
    @Environment(AppConfiguration.self) private var config
    let day: SpendingCalendarMonth.Day

    private var expenseCount: Int { day.expenses.count + day.upcomingExpenses.count }

    var body: some View {
        ViewThatFits(in: .vertical) {
            details
            ScrollView { details }
        }
        .frame(maxHeight: 340)
        .fontDesign(.rounded)
        .foregroundStyle(DashboardCardStyle.label)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("expense-calendar-day-details")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: DashboardCardStyle.spacing) {
            HStack(spacing: DashboardCardStyle.spacing) {
                VStack(alignment: .leading, spacing: 3) {
                    summary
                        .font(DashboardCardStyle.row)
                        .foregroundStyle(DashboardCardStyle.secondary)
                    if !day.isEmpty {
                        Text(day.amount.currencyString(code: config.ledgerCurrencyCode))
                            .font(DashboardCardStyle.total)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .accessibilityIdentifier("expense-calendar-day-total")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                DashboardDateTile(day: day, style: .detail, isSelected: true)
                    .frame(minWidth: 44)
                    .fixedSize()
                    .accessibilitySortPriority(1)
            }
            if expenseCount > 1 {
                Divider()
                expenseList
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var summary: some View {
        if day.isEmpty {
            Text("No expenses")
        } else if expenseCount == 1, let expense = day.expenses.first {
            Text(expense.name).accessibilityValue(expense.category.rawValue)
        } else if expenseCount == 1, let expense = day.upcomingExpenses.first {
            Text("Upcoming: \(expense.name)").accessibilityValue(expense.category.rawValue)
        } else if day.expenses.isEmpty {
            Text("Upcoming")
        } else {
            Text("\(expenseCount) expenses")
        }
    }

    @ViewBuilder
    private var expenseList: some View {
        let mixed = !day.expenses.isEmpty && !day.upcomingExpenses.isEmpty
        let code = config.ledgerCurrencyCode
        if mixed {
            Text("Recorded Expenses").font(DashboardCardStyle.detail).foregroundStyle(DashboardCardStyle.secondary)
        }
        ForEach(day.expenses) { expense in
            ExpenseDetailRow(name: expense.name, amount: expense.amount.currencyString(code: code))
                .accessibilityValue(expense.category.rawValue)
        }
        if mixed {
            Text("Upcoming Expenses").font(DashboardCardStyle.detail).foregroundStyle(DashboardCardStyle.secondary)
        }
        ForEach(day.upcomingExpenses) { expense in
            ExpenseDetailRow(name: expense.name, amount: expense.amount.currencyString(code: code))
                .accessibilityValue(expense.category.rawValue)
        }
    }
}
