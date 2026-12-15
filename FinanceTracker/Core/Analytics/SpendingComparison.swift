import Foundation
import SageKit

struct SpendingComparison {
    struct Row: Identifiable {
        enum ID: Hashable {
            case tag(UUID?)
            case category(ExpenseCategory)
        }

        enum Source {
            case tag(TagSpending)
            case category(ExpenseCategory)
        }

        let source: Source
        let previous: Double
        let current: Double
        let change: Double

        var id: ID {
            switch source {
            case .tag(let tag): .tag(tag.id)
            case .category(let category): .category(category)
            }
        }

        var label: String {
            switch source {
            case .tag(let tag): tag.label
            case .category(let category): category.rawValue
            }
        }
    }

    let month: Date
    let previousMonth: Date
    let previousPeriod: String
    let summary: SpendingMonthSummary
    let change: Double?
    let tags: [Row]
    let categories: [Row]
    let highlight: Row?

    init(month: Date, expenses: [Expense], currencyCode: String, now: Date = .now, calendar: Calendar = .current) {
        self.month = calendar.dateInterval(of: .month, for: month)!.start
        previousMonth = calendar.date(byAdding: .month, value: -1, to: self.month)!
        let summary = SpendingMonthSummary(month: month, expenses: expenses, now: now, calendar: calendar)
        self.summary = summary
        if calendar.isDate(month, equalTo: now, toGranularity: .month) {
            let last = calendar.date(byAdding: .day, value: summary.previousDays.count - 1, to: previousMonth)!
            previousPeriod = (previousMonth..<last).formatted(.interval.month(.abbreviated).day())
        } else {
            previousPeriod = previousMonth.formatted(.dateTime.month(.wide))
        }

        let scale = pow(10.0, Double(LedgerCurrency.fractionDigits(for: currencyCode)))
        func rounded(_ value: Double) -> Double {
            let amount = (value * scale).rounded() / scale
            return amount == 0 ? 0 : amount
        }
        func row(_ source: Row.Source, _ previous: Double, _ current: Double) -> Row {
            Row(source: source, previous: rounded(previous), current: rounded(current), change: rounded(current - previous))
        }
        let before = TagSpending.totals(in: summary.previousExpenses, includeUntagged: true)
        let after = TagSpending.totals(in: summary.expenses, includeUntagged: true)
        tags = before.merging(after) { _, new in new }.values.map { tag in
            row(.tag(tag), before[tag.id]?.amount ?? 0, after[tag.id]?.amount ?? 0)
        }.sorted {
            abs($0.change) == abs($1.change) ? $0.label < $1.label : abs($0.change) > abs($1.change)
        }
        let previous = SpendingTotals(summary.previousExpenses)
        let current = SpendingTotals(summary.expenses)
        categories = ExpenseCategory.allCases.map {
            row(.category($0), previous[$0], current[$0])
        }.sorted { abs($0.change) > abs($1.change) }
        let delta = rounded(summary.total - summary.previousTotal)
        change = summary.previousExpenses.isEmpty ? nil : delta
        if change == nil || delta == 0 {
            highlight = nil
        } else {
            // Tags may overlap, so describe one signed change, never a percentage of the total.
            if let tag = tags.first(where: { $0.change * delta > 0 }), tag.id != .tag(nil) {
                highlight = tag
            } else {
                highlight = categories.first { $0.change * delta > 0 }
            }
        }
    }
}
