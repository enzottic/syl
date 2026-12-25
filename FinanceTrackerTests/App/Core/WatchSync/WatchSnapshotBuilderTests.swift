import Foundation
import SwiftData
import SwiftUI
import Testing
@testable import SageKit

@Suite("Watch snapshot builder")
@MainActor
struct WatchSnapshotBuilderTests {
    private let container: ModelContainer
    private let calendar: Calendar
    private let now: Date

    init() throws {
        container = try SageModelContainer.make(for: .test)
        calendar = .gregorian(in: "America/Los_Angeles")
        // Wednesday, in a week that runs into October.
        now = try #require(calendar.date(from: DateComponents(year: 2026, month: 9, day: 30, hour: 12)))
    }

    private func date(_ day: Int, month: Int = 9, hour: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    private func makeSnapshot(colorSource: ExpenseColorSource = .category) throws -> WatchSnapshot {
        try container.mainContext.save()
        return try #require(try WatchSnapshotBuilder.makeSnapshot(
            container: container, categoryColors: AppConfiguration.preview.categoryColors, currencyCode: "USD",
            budget: AppConfiguration.preview.budget, colorSource: colorSource, generatedAt: now, calendar: calendar
        ))
    }

    @Test
    func weekCrossesTheMonthWithRecordedAndUpcomingExpenses() throws {
        let context = container.mainContext
        context.insert(Expense(name: "Lunch", amount: 12, category: .wants, date: date(30)))
        context.insert(Expense(name: "Refund", amount: -5, category: .wants, date: date(30, hour: 10)))
        context.insert(RecurringExpenseRule(
            name: "Rent", amount: 900, note: "", category: .needs, frequency: .monthly, startDate: date(1, month: 10),
            recurrenceTimeZoneIdentifier: calendar.timeZone.identifier
        ))
        let snapshot = try makeSnapshot()
        let week = try #require(snapshot.week)
        #expect(week.map { calendar.component(.day, from: $0.date) } == [27, 28, 29, 30, 1, 2, 3])
        #expect(week[3].expenses.map(\.name) == ["Refund", "Lunch"])
        #expect(week[3].amount == 7)
        #expect(week[4].expenses.map(\.name) == ["Rent"])
        #expect(week[4].expenses.first?.isUpcoming == true)
        #expect(week[4].expenses.first?.symbolName == ExpenseCategory.needs.symbolName)
        #expect(snapshot.totalSpent == 7)
    }

    @Test
    func totalsIncludeExpensesDatedLaterThisMonth() throws {
        container.mainContext.insert(Expense(name: "Lunch", amount: 12, category: .wants, date: date(30)))
        container.mainContext.insert(Expense(name: "Concert", amount: 80, category: .wants, date: date(30, hour: 20)))
        container.mainContext.insert(Expense(name: "Next month", amount: 5, category: .wants, date: date(1, month: 10)))
        let snapshot = try makeSnapshot()
        #expect(snapshot.totalSpent == 92)
        #expect(snapshot.categories.first { $0.categoryName == "Wants" }?.totalSpent == 92)
        #expect(snapshot.spendingPoints.last?.cumulativeSpent == 12)
    }

    @Test
    func busyDaySendsItsLatestExpensesAndCountsTheRest() throws {
        for index in 0..<11 {
            container.mainContext.insert(Expense(name: "\(index)", amount: 1, date: date(29).addingTimeInterval(Double(index))))
        }
        let snapshot = try makeSnapshot()
        let day = try #require(snapshot.week?[2])
        #expect(day.expenses.map(\.name) == (3...10).reversed().map(String.init))
        #expect(day.hiddenExpenseCount == 3)
        #expect(day.amount == 11)
    }

    @Test
    func tagsSupplyTheGlyphAndOptionallyTheColor() throws {
        let tag = ExpenseTag(name: "Coffee", uiColor: .red, emoji: "☕️")
        container.mainContext.insert(tag)
        container.mainContext.insert(Expense(name: "Latte", amount: 6, category: .wants, date: date(30), tags: [tag]))
        let byCategory = try #require(try makeSnapshot().week?[3].expenses.first)
        let byTag = try #require(try makeSnapshot(colorSource: .tag).week?[3].expenses.first)
        #expect(byCategory.symbolName == nil)
        #expect(byCategory.emoji == "☕️")
        #expect(byCategory.color != byTag.color)
        #expect(byTag.color.red > 0.9)
    }

    @Test
    func upcomingIsSortedLimitedAndDropsBillsOnceTheyAreDue() throws {
        for day in (2...8).reversed() {
            container.mainContext.insert(RecurringExpenseRule(
                name: "\(day)", amount: 10, note: "", category: .needs, frequency: .monthly, startDate: date(day),
                recurrenceTimeZoneIdentifier: calendar.timeZone.identifier
            ))
        }
        let snapshot = try makeSnapshot()
        #expect(snapshot.upcoming?.map(\.name) == ["2", "3", "4", "5", "6"])
        #expect(snapshot.upcoming(at: date(4, month: 10, hour: 23)).map(\.name) == ["4", "5", "6"])
    }

    /// In Havana, 8 March 2026 starts at 1 AM.
    @Test(arguments: [7, 8, 9, 14, 15])
    func recentDaysKeepTheirTotalsWhenClocksChangeAtMidnight(today: Int) throws {
        let calendar = Calendar.gregorian(in: "America/Havana")
        func date(_ day: Int, hour: Int) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour))!
        }
        for day in 1...today {
            container.mainContext.insert(Expense(name: "Lunch", amount: Double(day), category: .wants, date: date(day, hour: 9)))
        }
        try container.mainContext.save()
        let snapshot = try #require(try WatchSnapshotBuilder.makeSnapshot(
            container: container, categoryColors: AppConfiguration.preview.categoryColors, currencyCode: "USD",
            budget: AppConfiguration.preview.budget, generatedAt: date(today, hour: 12), calendar: calendar
        ))
        #expect(snapshot.recentDays.map(\.amount) == (today - 6...today).map(Double.init))
        #expect(snapshot.recentDays.map(\.date) == (today - 6...today).map { calendar.startOfDay(for: date($0, hour: 12)) })
    }
}
