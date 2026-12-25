import Foundation

/// Recorded spending for a month, with the matching part of the previous month.
public struct SpendingMonthSummary {
    public struct Point: Identifiable {
        public let day: Int
        public let total: Double
        public var id: Int { day }

        public init(day: Int, total: Double) {
            self.day = day
            self.total = total
        }
    }

    public let expenses: [Expense]
    public let total: Double
    public let previousExpenses: [Expense]
    public let previousDays: [Point]
    public let previousTotal: Double
    public let days: [Point]
    public let categoryDays: [ExpenseCategory: [Point]]

    public init(month: Date, expenses: [Expense], now: Date = Date(), calendar: Calendar = .current) {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let dayRange = calendar.range(of: .day, in: .month, for: month),
              let previousStart = calendar.date(byAdding: .month, value: -1, to: interval.start),
              interval.start <= now else {
            self.expenses = []
            total = 0
            previousExpenses = []
            previousDays = []
            previousTotal = 0
            days = []
            categoryDays = [:]
            return
        }

        let isCurrent = now < interval.end
        let visibleDays = isCurrent ? calendar.component(.day, from: now) : dayRange.count
        // Compare at the same local wall time, or use the whole previous month if it's shorter.
        let previousCutoff: Date
        if isCurrent, let lastMonth = calendar.date(byAdding: .month, value: -1, to: now),
           calendar.component(.day, from: lastMonth) == visibleDays {
            previousCutoff = lastMonth
        } else {
            previousCutoff = interval.start
        }

        var selected: [Expense] = []
        var daily: [Int: Double] = [:]
        var byCategory: [ExpenseCategory: [Int: Double]] = [:]
        var previous: [Expense] = []
        var previousDaily: [Int: Double] = [:]

        for expense in expenses where expense.date <= now && expense.date < interval.end {
            if expense.date >= interval.start {
                let day = calendar.component(.day, from: expense.date)
                daily[day, default: 0] += expense.amount
                byCategory[expense.category, default: [:]][day, default: 0] += expense.amount
                selected.append(expense)
            } else if expense.date >= previousStart && expense.date <= previousCutoff {
                previous.append(expense)
                previousDaily[calendar.component(.day, from: expense.date), default: 0] += expense.amount
            }
        }

        self.expenses = selected
        total = selected.total
        previousExpenses = previous
        previousTotal = previous.total
        let previousDayCount = previousCutoff == interval.start
            ? calendar.dateComponents([.day], from: previousStart, to: interval.start).day!
            : visibleDays
        previousDays = Self.cumulative(previousDaily, dayCount: previousDayCount)
        days = Self.cumulative(daily, dayCount: visibleDays)
        categoryDays = Dictionary(uniqueKeysWithValues: ExpenseCategory.allCases.map {
            ($0, Self.cumulative(byCategory[$0] ?? [:], dayCount: visibleDays))
        })
    }

    private static func cumulative(_ daily: [Int: Double], dayCount: Int) -> [Point] {
        var running = 0.0
        return (1...dayCount).map { day in
            running += daily[day, default: 0]
            return Point(day: day, total: running)
        }
    }
}
