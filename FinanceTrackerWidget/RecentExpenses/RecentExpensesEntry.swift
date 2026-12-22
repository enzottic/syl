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
            let expenses = try store.fetchRecentExpenses(limit: 5).map { ExpenseSnapshot($0, colorSource: colorSource) }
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
        ExpenseSnapshot(id: UUID(), name: "Dinner Out", amount: 64.20, category: .wants,
                        date: .now.addingTimeInterval(-2 * 86_400), glyph: .symbol("fork.knife"), tagColor: .red),
        ExpenseSnapshot(id: UUID(), name: "Gas", amount: 42.18, category: .needs,
                        date: .now.addingTimeInterval(-3 * 86_400), glyph: .symbol("fuelpump"), tagColor: .indigo),
    ], todayTotal: 103.42, currencyCode: "USD")
}
