import Foundation
import SwiftData
import SwiftUI

/// Full-period totals include refunds and any future-dated entries in the query.
public struct SpendingTotals: Sendable {
    public let total: Double
    private let categories: [ExpenseCategory: Double]

    public init(_ expenses: [Expense]) {
        var categories: [ExpenseCategory: Double] = [:]
        var total = 0.0
        for expense in expenses {
            categories[expense.category, default: 0] += expense.amount
            total += expense.amount
        }
        self.categories = categories.mapValues(\.withoutSummingError)
        self.total = total.withoutSummingError
    }

    public init(categories: [ExpenseCategory: Double]) {
        self.categories = categories
        total = categories.values.reduce(0, +)
    }

    public subscript(_ category: ExpenseCategory?) -> Double {
        guard let category else { return total }
        return categories[category, default: 0]
    }
}

public extension [Expense] {
    var total: Double {
        self.reduce(0) { $0 + $1.amount }.withoutSummingError
    }
}

extension Double {
    /// Binary fractions don't cancel exactly: 0.3 - 0.1 - 0.2 would display as "-$0.00".
    /// Four digits cover every currency's minor unit, and adding zero clears a negative zero.
    var withoutSummingError: Double { (self * 10_000).rounded() / 10_000 + 0 }
}

public struct TagSpending: Identifiable {
    public let id: UUID?
    public let label: String
    public let glyph: TagGlyph?
    public let tintColor: Color?
    public private(set) var amount = 0.0

    /// Tag budgets span categories. Count each purchase or refund in full once per tag, even if hidden.
    public static func totals(in expenses: [Expense], includeUntagged: Bool = false) -> [UUID?: Self] {
        var totals: [UUID?: Self] = [:]
        for expense in expenses {
            var seen = Set<UUID>()
            for tag in expense.tags ?? [] where !tag.isDeleted && seen.insert(tag.id).inserted {
                totals[tag.id, default: Self(id: tag.id, label: tag.name, glyph: tag.glyph, tintColor: tag.color)]
                    .amount += expense.amount
            }
            if seen.isEmpty && includeUntagged {
                totals[nil, default: Self(id: nil, label: "Untagged", glyph: nil, tintColor: nil)].amount += expense.amount
            }
        }
        return totals.mapValues { spending in
            var spending = spending
            spending.amount = spending.amount.withoutSummingError
            return spending
        }
    }

    public static func ranked(in expenses: [Expense], limit: Int = 5, includeUntagged: Bool = false) -> [Self] {
        let rows = totals(in: expenses, includeUntagged: includeUntagged).values
        let ranked = rows.sorted { $0.amount == $1.amount ? $0.label < $1.label : $0.amount > $1.amount }
        return Array(ranked.prefix(limit))
    }
}
