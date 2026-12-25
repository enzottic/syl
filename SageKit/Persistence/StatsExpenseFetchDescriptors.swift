import Foundation
import SwiftData

public enum StatsExpenseFetchDescriptors {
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
}
