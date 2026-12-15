import Foundation

/// Recorded monthly spending and a calendar-day baseline from recent complete months.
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
    public var change: Double? { previousTotal > 0 ? (total - previousTotal) / previousTotal : nil }
    public let averageDays: [Point]
    public let historicalMonthCount: Int

    /// Keep every chart line stable while the category filter changes the totals and baseline.
    public let days: [Point]
    public let categoryDays: [ExpenseCategory: [Point]]

    public init(month: Date, expenses: [Expense], category: ExpenseCategory? = nil, firstRecordedDate: Date? = nil,
                now: Date = Date(), calendar: Calendar = .current) {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let dayRange = calendar.range(of: .day, in: .month, for: month),
              let previousStart = calendar.date(byAdding: .month, value: -1, to: interval.start),
              let historyStart = calendar.date(byAdding: .month, value: -6, to: interval.start),
              interval.start <= now else {
            self.expenses = []
            total = 0
            previousExpenses = []
            previousDays = []
            previousTotal = 0
            days = []
            categoryDays = [:]
            averageDays = []
            historicalMonthCount = 0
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
        var history: [Int: Double] = [:]
        var previous: [Expense] = []
        var previousDaily: [Int: Double] = [:]
        var earliest = firstRecordedDate ?? interval.start

        for expense in expenses where expense.date <= now && expense.date < interval.end {
            let matches = category == nil || category == expense.category
            if expense.date >= interval.start {
                let day = calendar.component(.day, from: expense.date)
                daily[day, default: 0] += expense.amount
                byCategory[expense.category, default: [:]][day, default: 0] += expense.amount
                if matches { selected.append(expense) }
            } else if matches {
                earliest = min(earliest, expense.date)
                if expense.date >= previousStart && expense.date <= previousCutoff {
                    previous.append(expense)
                    previousDaily[calendar.component(.day, from: expense.date), default: 0] += expense.amount
                }
                if expense.date >= historyStart {
                    history[calendar.component(.day, from: expense.date), default: 0] += expense.amount
                }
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

        // Pool by day number before dividing. Short months carry their last total forward,
        // and empty months count only after the first known record.
        let first = calendar.dateInterval(of: .month, for: max(earliest, historyStart))?.start ?? interval.start
        let count = calendar.dateComponents([.month], from: min(first, interval.start), to: interval.start).month ?? 0
        historicalMonthCount = count
        averageDays = count == 0 ? [] : Self.cumulative(history, dayCount: dayRange.count, divisor: Double(count))
    }

    private static func cumulative(_ daily: [Int: Double], dayCount: Int, divisor: Double = 1) -> [Point] {
        var running = 0.0
        return (1...dayCount).map { day in
            running += daily[day, default: 0]
            return Point(day: day, total: running / divisor)
        }
    }
}
