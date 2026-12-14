import Foundation
import SwiftData
import SwiftUI
import WidgetKit
import SageKit

struct RecentExpensesEntry: WidgetCurrencyEntry {
    let date: Date
    let expenses: [ExpenseSnapshot]
    var todayTotal: Double = 0
    var isUnavailable = false
    var currencyCode: String? = LedgerCurrency.currentCode

    @MainActor
    static func load(at date: Date) -> Self {
        guard let store = ExpenseStore.shared, let today = Calendar.current.dateInterval(of: .day, for: date) else {
            return Self(date: date, expenses: [], isUnavailable: true)
        }
        do {
            let colorSource = ExpenseColorSource.load()
            let expenses = try store.fetchRecentExpenses(limit: 3).map { expense in
                let tag = expense.tags?.first { !$0.isDeleted }
                return ExpenseSnapshot(id: expense.id, name: expense.name, amount: expense.amount,
                                       category: expense.category, date: expense.date,
                                       glyph: tag?.glyph, tagColor: colorSource == .tag ? tag?.color : nil)
            }
            let total = try store.fetchExpenses(from: today.start, to: today.end).total
            return Self(date: date, expenses: expenses, todayTotal: total)
        } catch {
            return Self(date: date, expenses: [], isUnavailable: true)
        }
    }

    static let preview = RecentExpensesEntry(date: .now, expenses: [
        ExpenseSnapshot(id: UUID(), name: "Groceries", amount: 87.43, category: .needs, date: .now,
                        glyph: .symbol("basket.fill"), tagColor: .green),
        ExpenseSnapshot(id: UUID(), name: "Netflix", amount: 15.99, category: .wants, date: .now,
                        glyph: .symbol("play.rectangle.fill"), tagColor: .teal),
        ExpenseSnapshot(id: UUID(), name: "Savings Transfer", amount: 200.0, category: .savings,
                        date: .now.addingTimeInterval(-86_400)),
    ], todayTotal: 103.42, currencyCode: "USD")
}
