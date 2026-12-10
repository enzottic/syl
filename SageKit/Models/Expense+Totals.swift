import Foundation

public extension [Expense] {
    var total: Double {
        reduce(0) { $0 + $1.amount }
    }

    var wantsUsed: Double { filter { $0.category == .wants }.total }
    var needsUsed: Double { filter { $0.category == .needs }.total }
    var savingsUsed: Double { filter { $0.category == .savings }.total }

    /// Total spent against `tag` within the calendar month containing `month`.
    /// Counts an expense once if it carries the tag, regardless of its category.
    func monthlyTotal(for tag: ExpenseTag, in month: Date = .now, calendar: Calendar = .current) -> Double {
        filter { expense in
            calendar.isDate(expense.date, equalTo: month, toGranularity: .month)
                && (expense.tags ?? []).contains { $0.id == tag.id }
        }
        .total
    }
}
