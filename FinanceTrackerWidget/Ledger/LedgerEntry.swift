import Foundation
import SageKit
import SwiftUI
import WidgetKit

/// This month's days, bills and tags as plain values, safe to render after the store is gone.
struct LedgerEntry: WidgetCurrencyEntry {
    struct Day: Identifiable {
        let date: Date
        var expenses: [ExpenseSnapshot] = []
        var upcoming: [ExpenseSnapshot] = []
        var id: Date { date }
        var spent: Double { expenses.reduce(0) { $0 + $1.amount } }
        var amount: Double { upcoming.reduce(spent) { $0 + $1.amount } }
    }

    struct Tag: Identifiable {
        let id: UUID
        let name: String
        let amount: Double
        let glyph: TagGlyph
        let color: Color
    }

    let date: Date
    var days: [Day] = []
    var week: [Day] = []
    var leadingEmptyDays = 0
    var spent = 0.0
    var upcoming: [ExpenseSnapshot] = []
    var tags: [Tag] = []
    var isUnavailable = false
    var currencyCode: String? = LedgerCurrency.currentCode

    var today: Day? { week.first { Calendar.current.isDate($0.date, inSameDayAs: date) } }
    var upcomingThisMonth: Double { days.flatMap(\.upcoming).reduce(0) { $0 + $1.amount } }

    @MainActor
    static func load(at date: Date) -> Self {
        let calendar = Calendar.current
        guard let store = ExpenseStore.shared, let month = calendar.dateInterval(of: .month, for: date) else {
            return Self(date: date, isUnavailable: true)
        }
        do {
            let week = SpendingCalendarMonth.weekInterval(in: month, now: date, calendar: calendar)
            let window = DateInterval(start: min(month.start, week?.start ?? month.start),
                                      end: max(month.end, week?.end ?? month.end))
            let rules = try store.fetchRecurringRules()
            let ledger = SpendingCalendarMonth(
                month: date, expenses: try store.fetchExpenses(from: window.start, to: window.end),
                recurringRules: rules, now: date,
                existingRecurringExpenses: try store.fetchRecurringExpenses(scheduledIn: window), calendar: calendar
            )
            let colorSource = ExpenseColorSource.load()
            func snapshot(_ day: SpendingCalendarMonth.Day) -> Day {
                Day(date: day.date, expenses: day.expenses.map { ExpenseSnapshot($0, colorSource: colorSource) },
                    upcoming: day.upcomingExpenses.map { ExpenseSnapshot($0.rule, date: $0.date, colorSource: colorSource) })
            }
            return Self(
                date: date, days: ledger.days.map(snapshot), week: ledger.week.map(snapshot),
                leadingEmptyDays: ledger.leadingEmptyDays, spent: ledger.recordedExpenses.total,
                upcoming: UpcomingRecurringRule.sorted(rules, asOf: date, calendar: calendar).prefix(3)
                    .map { ExpenseSnapshot($0.rule, date: $0.date, colorSource: colorSource) },
                tags: TagSpending.ranked(in: ledger.recordedExpenses, limit: 3).compactMap { tag in
                    tag.id.map { Tag(id: $0, name: tag.label, amount: tag.amount, glyph: tag.glyph ?? .symbol("tag"),
                                     color: tag.tintColor ?? .sageTint) }
                }
            )
        } catch {
            return Self(date: date, isUnavailable: true)
        }
    }

    static var quietDayPreview: Self {
        var entry = preview
        for index in entry.week.indices where Calendar.current.isDate(entry.week[index].date, inSameDayAs: entry.date) {
            entry.week[index].expenses = []
        }
        return entry
    }

    static var emptyWeekPreview: Self {
        var entry = preview
        entry.week = entry.week.map { Day(date: $0.date) }
        return entry
    }

    static var preview: Self {
        let calendar = Calendar.current
        let now = Date.now
        let month = calendar.dateInterval(of: .month, for: now)!
        let week = calendar.dateInterval(of: .weekOfYear, for: now)!
        let today = calendar.startOfDay(for: now)
        let recent = RecentExpensesEntry.preview.expenses
        func date(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today)! }
        let bills = [
            ExpenseSnapshot(id: UUID(), name: "Music", amount: 11.99, category: .wants, date: date(1), glyph: .symbol("music.note"), tagColor: .teal),
            ExpenseSnapshot(id: UUID(), name: "Gym", amount: 45, category: .wants, date: date(4), glyph: .symbol("dumbbell"), tagColor: .orange),
            ExpenseSnapshot(id: UUID(), name: "Phone Bill", amount: 65, category: .needs, date: date(6), glyph: .symbol("iphone"), tagColor: .blue),
        ]
        func days(_ interval: DateInterval) -> [Day] {
            var days: [Day] = []
            var day = interval.start
            while day < interval.end {
                var expenses = recent.filter { calendar.isDate($0.date, inSameDayAs: day) }
                let number = calendar.component(.day, from: day)
                if expenses.isEmpty, day < today, number % 4 != 0 {
                    expenses = [ExpenseSnapshot(id: UUID(), name: "Groceries", amount: number == 1 ? 1400 : Double(number * 37 % 90 + 8),
                                                category: .needs, date: day)]
                }
                days.append(Day(date: day, expenses: expenses, upcoming: bills.filter { calendar.isDate($0.date, inSameDayAs: day) }))
                day = calendar.date(byAdding: .day, value: 1, to: day)!
            }
            return days
        }
        return Self(
            date: now, days: days(month), week: days(week),
            leadingEmptyDays: calendar.component(.weekday, from: month.start) - 1, spent: 3562.23, upcoming: bills,
            tags: [
                Tag(id: UUID(), name: "Rent", amount: 1400, glyph: .symbol("house"), color: .blue),
                Tag(id: UUID(), name: "Groceries", amount: 412.36, glyph: .symbol("basket"), color: .green),
                Tag(id: UUID(), name: "Dining", amount: 286.10, glyph: .symbol("fork.knife"), color: .red),
            ],
            currencyCode: "USD"
        )
    }
}
