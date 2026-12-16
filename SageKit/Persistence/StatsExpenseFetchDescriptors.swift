import Foundation
import SwiftData

public enum StatsExpenseFetchDescriptors {
    /// Selecting a recent bar leaves the six-month window in place.
    public static func lastBarMonth(selectedMonth: Date, currentMonth: Date, calendar: Calendar = .current) -> Date {
        let recentStart = calendar.date(byAdding: .month, value: -5, to: currentMonth)!
        return selectedMonth < recentStart ? selectedMonth : currentMonth
    }

    public static func window(
        selectedMonth: Date,
        currentMonth: Date,
        tagID: UUID? = nil,
        calendar: Calendar = .current
    ) -> FetchDescriptor<Expense> {
        let chartEnd = lastBarMonth(selectedMonth: selectedMonth, currentMonth: currentMonth, calendar: calendar)
        let start = calendar.date(byAdding: .month, value: -6, to: selectedMonth)!
        let end = calendar.date(byAdding: .month, value: 1, to: chartEnd)!
        return window(in: DateInterval(start: start, end: end), tagID: tagID)
    }

    public static func window(in interval: DateInterval, tagID: UUID? = nil) -> FetchDescriptor<Expense> {
        let start = interval.start
        let end = interval.end
        var descriptor = ExpenseFetchDescriptors.range(start: start, end: end)
        if let tagID {
            descriptor.predicate = #Predicate { expense in
                expense.date >= start && expense.date < end &&
                (expense.tags?.contains { $0.id == tagID } == true)
            }
        }
        return descriptor
    }

    /// Empty months count toward the average only after the first matching expense.
    public static func earliest(category: ExpenseCategory?, tagID: UUID?) -> FetchDescriptor<Expense> {
        let predicate: Predicate<Expense>?
        switch (category, tagID) {
        case (let category?, let tagID?):
            predicate = #Predicate { expense in
                expense.category == category &&
                (expense.tags?.contains { $0.id == tagID } == true)
            }
        case (let category?, nil):
            predicate = #Predicate { $0.category == category }
        case (nil, let tagID?):
            predicate = #Predicate { expense in
                expense.tags?.contains { $0.id == tagID } == true
            }
        case (nil, nil):
            predicate = nil
        }

        var descriptor = FetchDescriptor<Expense>(
            predicate: predicate,
            sortBy: [SortDescriptor(\.date)]
        )
        descriptor.fetchLimit = 1
        return descriptor
    }
}
