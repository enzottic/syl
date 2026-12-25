import Foundation
import Testing
@testable import SageKit

@Suite("Spending totals")
@MainActor
struct SpendingTotalsTests {
    @Test
    func refundsThatCancelAPurchaseTotalExactlyZero() {
        let tag = ExpenseTag.dining
        let expenses = [0.3, -0.1, -0.2].map { Expense(name: "Coffee", amount: $0, category: .wants, tags: [tag]) }
        let totals = SpendingTotals(expenses)
        for total in [expenses.total, totals.total, totals[.wants], TagSpending.ranked(in: expenses)[0].amount] {
            #expect(total == 0)
            #expect(total.sign == .plus)
        }
    }

    @Test(arguments: [(0.1, 0.2, 0.3), (1.005, 2.001, 3.006), (999_999_999.99, 0.01, 1_000_000_000)])
    func totalsKeepEveryMinorUnit(first: Double, second: Double, total: Double) {
        #expect([first, second].map { Expense(name: "Item", amount: $0) }.total == total)
    }
}
