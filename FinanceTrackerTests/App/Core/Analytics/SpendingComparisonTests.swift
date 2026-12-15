import Foundation
import SageKit
import Testing
import UIKit

@Suite("Home spending comparison")
@MainActor
struct SpendingComparisonTests {
    private let calendar = Calendar(identifier: .gregorian)

    @Test
    func comparesOnlyElapsedDaysAndNetsRefundsWithinEachTag() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12)))
        let cutoff = try #require(calendar.date(byAdding: .month, value: -1, to: now))
        let dining = ExpenseTag(name: "Dining", uiColor: .orange, emoji: "")
        let travel = ExpenseTag(name: "Travel", uiColor: .blue, emoji: "")
        let expenses = [
            Expense(name: "Lunch", amount: 24, category: .wants, date: cutoff, tags: [dining]),
            Expense(name: "Later", amount: 300, date: cutoff.addingTimeInterval(1)),
            Expense(name: "Lunch", amount: 24, category: .wants, date: now, tags: [dining, travel]),
            Expense(name: "Dinner", amount: 24, category: .wants, date: now, tags: [dining]),
            Expense(name: "Refund", amount: -4, category: .wants, date: now, tags: [dining, travel]),
            Expense(name: "Future", amount: 500, date: now.addingTimeInterval(1))
        ]
        let comparison = SpendingComparison(month: now, expenses: expenses, currencyCode: "USD", now: now, calendar: calendar)
        #expect(comparison.change == 20)
        #expect(comparison.summary.previousDays.last?.total == 24)
        #expect(comparison.summary.previousDays.count == 15)
        #expect(comparison.categories.first { $0.id == .category(.wants) }?.change == 20)
        let highlight = try #require(comparison.highlight)
        #expect(highlight.id == .tag(dining.id))
        #expect(highlight.change == 20)
        #expect(highlight.previous == 24)
        #expect(highlight.current == 44)
    }

    @Test
    func ranksChangesByMagnitudeAndKeepsZeroCategories() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 6, day: 15)))
        let previous = try #require(calendar.date(byAdding: .month, value: -1, to: now))
        let expenses = [
            Expense(name: "Groceries", amount: 30, category: .needs, date: now, tags: [.groceries]),
            Expense(name: "Dinner", amount: 80, category: .wants, date: previous, tags: [.dining])
        ]
        let comparison = SpendingComparison(month: now, expenses: expenses, currencyCode: "USD", now: now, calendar: calendar)
        #expect(comparison.tags.map(\.change) == [-80, 30])
        #expect(comparison.categories.map(\.id) == [.category(.wants), .category(.needs), .category(.savings)])
        #expect(comparison.categories.map(\.change) == [-80, 30, 0])
        guard case .tag(let tag) = comparison.tags.first?.source else {
            Issue.record("The previous-only tag is missing")
            return
        }
        #expect(tag.glyph == ExpenseTag.dining.glyph)
        #expect(tag.tintColor == ExpenseTag.dining.color)
    }

    @Test
    func missingHistoryAndRoundingNoiseDoNotProduceExplanations() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 31)))
        let expenses = [Expense(name: "A", amount: 0.1, date: now), Expense(name: "B", amount: 0.2, date: now)]
        let first = SpendingComparison(month: now, expenses: expenses, currencyCode: "USD", now: now, calendar: calendar)
        #expect(first.change == nil)
        #expect(first.highlight == nil)

        let february = try #require(calendar.date(byAdding: .month, value: -1, to: now))
        let previous = Expense(name: "Previous", amount: 0.3, date: february)
        let same = SpendingComparison(month: now, expenses: expenses + [previous], currencyCode: "USD", now: now, calendar: calendar)
        #expect(same.summary.previousDays.count == 28)
        #expect(same.change == 0)
        #expect(same.highlight == nil)
    }

    @Test
    func keepsPreviousOnlyTagsAndFallsBackToCategoryWhenUntaggedSpendingFalls() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 5, day: 1)))
        let april = try #require(calendar.date(byAdding: .month, value: -1, to: now))
        let march = try #require(calendar.date(byAdding: .month, value: -2, to: now))
        let tag = ExpenseTag(name: "Travel", uiColor: .blue, emoji: "")
        let expenses = [
            Expense(name: "Bus", amount: 5, category: .needs, date: march, tags: [tag]),
            Expense(name: "Taxi", amount: 50, category: .needs, date: march),
            Expense(name: "Train", amount: 10, category: .needs, date: april)
        ]
        let comparison = SpendingComparison(month: april, expenses: expenses, currencyCode: "USD", now: now, calendar: calendar)
        #expect(comparison.summary.previousDays.count == 31)
        #expect(comparison.tags.first { $0.id == .tag(tag.id) }?.change == -5)
        #expect(comparison.change == -45)
        #expect(comparison.highlight?.id == .category(.needs))
    }
}
