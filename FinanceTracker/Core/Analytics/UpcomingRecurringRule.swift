import Foundation
import SageKit
import SwiftData

struct UpcomingRecurringRule: Identifiable {
    let rule: RecurringExpenseRule
    let date: Date

    var id: PersistentIdentifier { rule.persistentModelID }

    static func sorted(_ rules: [RecurringExpenseRule], asOf now: Date, calendar: Calendar = .current) -> [Self] {
        rules.compactMap { rule -> Self? in
            // A pending catch-up occurrence can outlive the schedule's end date.
            if let end = rule.endDate, end < now { return nil }
            guard let date = rule.nextOccurrence(after: now, calendar: calendar) else { return nil }
            return Self(rule: rule, date: date)
        }.sorted { $0.date < $1.date }
    }
}
