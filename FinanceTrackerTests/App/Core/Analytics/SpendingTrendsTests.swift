import Foundation
import SageKit
import Testing

@Suite("Dashboard spending trends")
@MainActor
struct SpendingTrendsTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Denver")!
        calendar.firstWeekday = 2
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    @Test
    func sixMonthsIncludeEmptyPeriodsAndNetRefundsThroughNow() {
        let now = date(2026, 2, 15).addingTimeInterval(3600)
        let month = calendar.dateInterval(of: .month, for: now)!
        let trends = SpendingTrends(month: month, timeframe: .months, referenceDate: now, calendar: calendar)
        let expenses = [
            Expense(name: "Too old", amount: 100, date: date(2025, 8, 31)),
            Expense(name: "Rent", amount: 900, category: .needs, date: date(2025, 9, 1)),
            Expense(name: "Deposit", amount: 30, category: .savings, date: month.start),
            Expense(name: "Dinner", amount: 25, category: .wants, date: now),
            Expense(name: "Refund", amount: -5, category: .wants, date: now),
            Expense(name: "Later", amount: 200, date: now.addingTimeInterval(1))
        ]
        let periods = trends.periods(in: expenses, now: now)
        #expect(trends.window.start == date(2025, 9, 1))
        #expect(periods.map(\.total) == [900, 0, 0, 0, 0, 50])
        #expect(periods.filter(\.isInProgress).map(\.start) == [month.start])
        #expect(trends.periods(in: expenses, category: .wants, now: now).map(\.total) == [0, 0, 0, 0, 0, 20])
    }

    @Test
    func sixCalendarWeeksCrossDaylightSavingAndStopAtTheSelectedMonth() {
        let now = date(2026, 4, 7)
        let march = calendar.dateInterval(of: .month, for: date(2026, 3, 1))!
        let trends = SpendingTrends(month: march, timeframe: .weeks, referenceDate: now, calendar: calendar)
        let expenses = [
            Expense(name: "Sunday", amount: -5, date: date(2026, 3, 9).addingTimeInterval(-1)),
            Expense(name: "Monday", amount: 12, date: date(2026, 3, 9)),
            Expense(name: "Month end", amount: 8, date: march.end.addingTimeInterval(-1)),
            Expense(name: "Next month", amount: 40, date: march.end)
        ]
        let periods = trends.periods(in: expenses, now: now)
        #expect(trends.window == DateInterval(start: date(2026, 2, 23), end: march.end))
        #expect(periods.map(\.total) == [0, -5, 12, 0, 0, 8])
        #expect(periods.filter(\.isInProgress).isEmpty)
        #expect(periods.last?.start == date(2026, 3, 30))
        #expect(periods.last?.lastDay == date(2026, 3, 31))
    }
}
