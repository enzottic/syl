import AppIntents
import Foundation
import SwiftData
import Testing
import UIKit
@testable import SageKit

@Suite("Monthly spending shortcut", .sharedExpenseStore)
struct GetMonthlySpendingTotalIntentTests {
    @Test(arguments: [(false, false, 68.0), (true, false, 30.0), (false, true, 50.0), (true, true, 20.0)]) @MainActor
    func totalsCurrentMonthWithOptionalCategoryAndTag(useCategory: Bool, useTag: Bool, expected: Double) async throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        let now = Date.now
        let month = try #require(Calendar.current.dateInterval(of: .month, for: now))
        let tag = ExpenseTag(name: "Dining", uiColor: .systemBlue, emoji: "")
        store.context.insert(tag)
        store.addExpense(Expense(name: "Lunch", amount: 20, category: .needs, date: now, tags: [tag]))
        store.addExpense(Expense(name: "Dinner", amount: 30, category: .wants, date: now, tags: [tag]))
        store.addExpense(Expense(name: "Groceries", amount: 10, category: .needs, date: now))
        store.addExpense(Expense(name: "Savings", amount: 10, category: .savings, date: now))
        store.addExpense(Expense(name: "Refund", amount: -2, category: .wants, date: now))
        store.addExpense(Expense(name: "Previous month", amount: 100, category: .needs, date: month.start.addingTimeInterval(-1), tags: [tag]))
        store.addExpense(Expense(name: "Next month", amount: 200, category: .needs, date: month.end, tags: [tag]))
        try store.save()
        let intent = GetMonthlySpendingTotalIntent()
        intent.expenseStore = store
        if useCategory { intent.category = .needs }
        if useTag { intent.tag = tag.entity }

        let result = try await intent.perform()

        #expect(result.value == expected)
    }

    @Test @MainActor
    func returnsZeroForEmptyLedger() async throws {
        let container = try SageModelContainer.make(for: .test)
        let intent = GetMonthlySpendingTotalIntent()
        intent.expenseStore = ExpenseStore(modelContainer: container)

        let result = try await intent.perform()

        #expect(result.value == 0)
    }

    @Test
    func totalDialogNamesEveryFilter() {
        func dialog(tag: String? = nil, category: ExpenseCategory? = nil, name: String? = nil) -> String {
            FindExpensesIntent.dialog(total: "$5", period: "today", tag: tag, category: category, nameFilter: name)
        }
        #expect(dialog() == "You spent $5 today.")
        #expect(dialog(name: "") == "You spent $5 today.")
        #expect(dialog(tag: "Food") == "You spent $5 on food today.")
        #expect(dialog(category: .wants) == "You spent $5 on wants today.")
        #expect(dialog(tag: "Food", category: .wants) == "You spent $5 on food in wants today.")
        #expect(dialog(name: "Pizza") == "You spent $5 on \"Pizza\" today.")
        #expect(dialog(category: .wants, name: "Pizza") == "You spent $5 on \"Pizza\" in wants today.")
        #expect(dialog(tag: "Food", category: .wants, name: "Pizza") == "You spent $5 on \"Pizza\" tagged food in wants today.")
    }

    @Test @MainActor
    func expenseTotalUsesRequestedTimePeriod() async throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        let yesterday = ExpenseTimePeriod.yesterday.dateRange
        store.addExpense(Expense(name: "Yesterday", amount: 25, date: yesterday.start))
        store.addExpense(Expense(name: "Today", amount: 50, date: yesterday.end))
        store.addExpense(Expense(name: "Earlier", amount: 100, date: yesterday.start.addingTimeInterval(-1)))
        try store.save()
        let intent = FindExpensesIntent()
        intent.expenseStore = store
        intent.timePeriod = .yesterday

        let result = try await intent.perform()

        #expect(result.value == 25)
    }
}
