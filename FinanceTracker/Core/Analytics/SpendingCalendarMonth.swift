import Foundation
import SageKit

/// The month grid and week strip share recorded and projected occurrences.
nonisolated struct SpendingCalendarMonth {
    struct UpcomingExpense: Identifiable {
        let id: String
        let rule: RecurringExpenseRule
        let date: Date
        // SwiftUI can redraw a day after its rule is deleted, when reading the rule would crash.
        let name: String
        let amount: Double
        let category: ExpenseCategory

        init(id: String, rule: RecurringExpenseRule, date: Date) {
            self.id = id
            self.rule = rule
            self.date = date
            name = rule.name
            amount = rule.amount
            category = rule.category
        }
    }

    struct Day: Identifiable {
        let date: Date
        let expenses: [Expense]
        let upcomingExpenses: [UpcomingExpense]
        var isEmpty: Bool { expenses.isEmpty && upcomingExpenses.isEmpty }
        var upcomingAmount: Double { upcomingExpenses.reduce(0) { $0 + $1.amount } }
        var amount: Double { expenses.reduce(0) { $0 + $1.amount } + upcomingAmount }
        var id: Date { date }
    }

    let leadingEmptyDays: Int
    let recordedExpenses: [Expense]
    let days: [Day]
    let week: [Day]

    static func weekInterval(in month: DateInterval, now: Date, calendar: Calendar) -> DateInterval? {
        guard (month.start..<month.end).contains(now) else { return nil }
        return calendar.dateInterval(of: .weekOfYear, for: now)
    }

    init(month: Date, expenses: [Expense], recurringRules: [RecurringExpenseRule] = [], now: Date = .now,
         existingRecurringExpenses: [Expense] = [], calendar: Calendar = .current) {
        guard let interval = calendar.dateInterval(of: .month, for: month) else {
            leadingEmptyDays = 0
            recordedExpenses = []
            days = []
            week = []
            return
        }

        // Weekday components are Sunday = 1, regardless of the locale's first weekday.
        leadingEmptyDays = calendar.component(.weekday, from: interval.start) - 1
        let weekInterval = Self.weekInterval(in: interval, now: now, calendar: calendar)
        let start = weekInterval.map { min(interval.start, $0.start) } ?? interval.start
        let end = weekInterval.map { max(interval.end, $0.end) } ?? interval.end
        var monthly: [Expense] = []
        var recorded: [Date: [Expense]] = [:]
        for expense in expenses {
            let date = expense.date
            guard date >= start && date < end else { continue }
            if date >= interval.start && date < interval.end { monthly.append(expense) }
            recorded[calendar.startOfDay(for: date), default: []].append(expense)
        }
        // Keep query order for Recent Expenses and exclude spillover days from the budget.
        recordedExpenses = monthly

        // Moving a generated expense must not make its original occurrence appear again.
        let existingKeys = Set((expenses + existingRecurringExpenses).compactMap { expense -> String? in
            if let key = expense.recurringOccurrenceKey { return key }
            guard let ruleID = expense.recurringExpenseId else { return nil }
            return RecurringExpenseOccurrence.safeKey(ruleID: ruleID, scheduledDate: expense.recurringScheduledDate ?? expense.date)
        })
        var upcoming: [Date: [UpcomingExpense]] = [:]
        let today = calendar.startOfDay(for: now)
        if end > today {
            for rule in recurringRules {
                let schedule = RecurringExpenseSchedule(rule: rule, legacyCalendar: calendar)
                var next = schedule.firstPendingOccurrence()
                while let occurrence = next, occurrence < end {
                    let day = calendar.startOfDay(for: occurrence)
                    if day >= today, occurrence >= start,
                       let key = RecurringExpenseOccurrence.safeKey(ruleID: rule.id, scheduledDate: occurrence),
                       !existingKeys.contains(key) {
                        upcoming[day, default: []].append(UpcomingExpense(id: key, rule: rule, date: occurrence))
                    }
                    next = schedule.nextOccurrence(after: occurrence)
                }
            }
        }

        var visibleDays: [Day] = []
        var date = start
        while date < end {
            visibleDays.append(Day(
                date: date,
                expenses: recorded[date, default: []].sorted { $0.date < $1.date },
                upcomingExpenses: upcoming[date, default: []].sorted { $0.date < $1.date }
            ))
            date = calendar.dateInterval(of: .day, for: date)!.end
        }
        days = visibleDays.filter { $0.date >= interval.start && $0.date < interval.end }
        week = weekInterval.map { interval in
            visibleDays.filter { $0.date >= interval.start && $0.date < interval.end }
        } ?? []
    }
}
