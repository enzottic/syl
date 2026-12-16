import Foundation
import SageKit

struct SpendingTrends {
    enum Timeframe {
        case months, weeks
    }

    struct Period: Identifiable {
        let start: Date
        let lastDay: Date
        let total: Double
        let isInProgress: Bool
        var id: Date { start }
    }

    let timeframe: Timeframe
    let window: DateInterval
    private let calendar: Calendar
    private let starts: [Date]

    init(month: DateInterval, timeframe: Timeframe, referenceDate: Date, calendar: Calendar = .current) {
        self.timeframe = timeframe
        self.calendar = calendar
        let unit: Calendar.Component = timeframe == .months ? .month : .weekOfYear
        let end = min(month.end, calendar.dateInterval(of: .day, for: referenceDate)!.end)
        let lastDay = calendar.date(byAdding: .day, value: -1, to: end)!
        let latest = calendar.dateInterval(of: unit, for: lastDay)!.start
        starts = (-5...0).map { calendar.date(byAdding: unit, value: $0, to: latest)! }
        window = DateInterval(start: starts[0], end: end)
    }

    func periods(in expenses: [Expense], category: ExpenseCategory? = nil, now: Date = .now) -> [Period] {
        var totals = Array(repeating: 0.0, count: starts.count)
        for expense in expenses where expense.date <= now && expense.date < window.end {
            guard category == nil || expense.category == category,
                  let index = starts.lastIndex(where: { $0 <= expense.date }) else { continue }
            totals[index] += expense.amount
        }
        return starts.indices.map { index in
            let end = index == starts.count - 1 ? window.end : starts[index + 1]
            return Period(start: starts[index], lastDay: calendar.date(byAdding: .day, value: -1, to: end)!,
                          total: totals[index], isInProgress: starts[index] <= now && now < end)
        }
    }
}
