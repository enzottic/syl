import Foundation
import Testing
@testable import SageKit

/// In Havana, Sunday 8 March 2026 starts at 1 AM.
@Suite("Clock changes at midnight")
struct MidnightClockChangeTests {
    private let calendar: Calendar = {
        var calendar = Calendar.gregorian(in: "America/Havana")
        calendar.firstWeekday = 1
        return calendar
    }()

    private func date(_ month: Int, _ day: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    @Test func periodsCoverWholeDays() {
        func interval(_ period: ExpenseTimePeriod, on day: Int) -> DateInterval {
            period.dateInterval(for: date(3, day, hour: 12), calendar: calendar)
        }
        let changeDay = DateInterval(start: date(3, 8, hour: 1), end: date(3, 9))
        #expect(interval(.today, on: 8) == changeDay)
        #expect(interval(.yesterday, on: 9) == changeDay)
        #expect(interval(.yesterday, on: 8) == DateInterval(start: date(3, 7), end: changeDay.start))
        #expect(interval(.thisWeek, on: 8) == DateInterval(start: changeDay.start, end: date(3, 15)))
        #expect(interval(.lastWeek, on: 8) == DateInterval(start: date(3, 1), end: changeDay.start))
        #expect(interval(.lastWeek, on: 15) == DateInterval(start: changeDay.start, end: date(3, 15)))
        #expect(interval(.thisMonth, on: 8) == DateInterval(start: date(3, 1), end: date(4, 1)))
        #expect(interval(.lastMonth, on: 8) == DateInterval(start: date(2, 1), end: date(3, 1)))
    }

    @Test func dayEndsAtTheNextMidnight() {
        let noon = date(3, 8, hour: 12)
        #expect(ExpenseSearchCriteria(startDate: noon, endDate: noon).dateInterval(calendar: calendar).end == date(3, 9))
        #expect(calendar.endOfDay(for: noon) < date(3, 9))
    }
}
