import SwiftData
import Testing
import UIKit
@testable import SageKit

@Suite("Expense search predicate")
struct ExpenseSearchPredicateTests {
    @Test @MainActor
    func pagesThroughNameMatchesThenFindsAnExpenseByTagOrNote() throws {
        let container = try SageModelContainer.make(for: .test)
        let context = container.mainContext
        let newestDate = Date.now
        var expected: [Expense] = []
        for index in 0..<205 {
            let expense = Expense(
                name: "Needle \(index)", amount: 1,
                date: newestDate.addingTimeInterval(Double(-index) * 86_400)
            )
            context.insert(expense)
            expected.append(expense)
        }
        let tag = ExpenseTag(name: "Groceries", uiColor: .blue, emoji: "🛒")
        let market = Expense(name: "Market", amount: 20, tags: [tag], note: "Weekly staples")
        context.insert(market)
        try context.save()

        for limit in [100, 200, 300] {
            let matches = try context.fetch(ExpenseFetchDescriptors.search("Needle", visibleLimit: limit))
            #expect(matches.map(\.id) == expected.prefix(limit + 1).map(\.id))
        }
        let changedQuery = try context.fetch(ExpenseFetchDescriptors.search("Grocer", visibleLimit: 100))
        #expect(changedQuery.map(\.id) == [market.id])
        #expect(try context.fetch(ExpenseFetchDescriptors.search("staples", visibleLimit: 100)).map(\.id) == [market.id])
        #expect(try context.fetch(ExpenseFetchDescriptors.search("Missing", visibleLimit: 100)).isEmpty)
    }
}
