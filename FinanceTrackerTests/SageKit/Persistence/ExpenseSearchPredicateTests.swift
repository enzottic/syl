import SwiftData
import Testing
import UIKit
@testable import SageKit

@Suite("Expense search predicate")
struct ExpenseSearchPredicateTests {
    @Test @MainActor
    func pagesThroughNameMatchesThenFindsAnExpenseByTag() throws {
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
        let market = Expense(name: "Market", amount: 20, tags: [tag])
        context.insert(market)
        try context.save()

        for limit in [100, 200, 300] {
            let matches = try context.fetch(ExpenseFetchDescriptors.search("Needle", visibleLimit: limit))
            #expect(matches.map(\.id) == expected.prefix(limit + 1).map(\.id))
        }
        let changedQuery = try context.fetch(ExpenseFetchDescriptors.search("Grocer", visibleLimit: 100))
        #expect(changedQuery.map(\.id) == [market.id])
        #expect(try context.fetch(ExpenseFetchDescriptors.search("Missing", visibleLimit: 100)).isEmpty)
    }

    @Test @MainActor
    func exactPageHasNoExtraMatchAndReflectsDeletion() throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        for _ in 0..<100 {
            store.addExpense(Expense(name: "Market", amount: 1, note: "Needle in a note"))
        }
        try store.save()
        let descriptor = ExpenseFetchDescriptors.search("Needle", visibleLimit: 100)
        let matches = try store.context.fetch(descriptor)
        #expect(matches.count == 100)
        let remainingIDs = Set(matches.dropFirst().map(\.id))
        store.deleteExpense(try #require(matches.first))
        try store.save()
        #expect(Set(try ModelContext(container).fetch(descriptor).map(\.id)) == remainingIDs)
    }
}
