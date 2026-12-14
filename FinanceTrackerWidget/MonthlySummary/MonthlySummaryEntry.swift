import Foundation
import WidgetKit
import SageKit

struct MonthlySummaryEntry: WidgetCurrencyEntry {
    let date: Date
    let month: ExpenseStore.MonthlySnapshot?
    var isUnavailable: Bool { month == nil }
    var currencyCode: String? = LedgerCurrency.currentCode

    @MainActor
    static func load(at date: Date) -> Self {
        Self(date: date, month: try? ExpenseStore.shared?.monthlySnapshot(for: date))
    }

    static let preview = MonthlySummaryEntry(
        date: .now,
        month: .init(spent: .init(categories: [.needs: 2016.91, .wants: 1045.32, .savings: 500]),
                     budget: MonthlyBudget(income: 7000), recentExpenses: RecentExpensesEntry.preview.expenses),
        currencyCode: "USD"
    )

    static let noIncomePreview = MonthlySummaryEntry(
        date: .now,
        month: .init(spent: .init(categories: [.needs: 181.42, .wants: 62.15]), budget: MonthlyBudget(),
                     recentExpenses: Array(RecentExpensesEntry.preview.expenses.prefix(2))),
        currencyCode: "USD"
    )
}
