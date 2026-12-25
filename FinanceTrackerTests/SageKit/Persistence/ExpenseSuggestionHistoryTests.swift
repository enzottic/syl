import Foundation
import SwiftData
import Testing
@testable import SageKit

@Suite("Expense suggestion history")
struct ExpenseSuggestionHistoryTests {
    @Test @MainActor
    func matchesNamesSavedWithATrailingSpace() throws {
        let container = try SageModelContainer.make(for: .test)
        let context = container.mainContext
        let now = Date.now
        context.insert(Expense(name: "Coffee ", amount: 4, date: now, tags: [.dining]))
        context.insert(Expense(name: "Coffee", amount: 5, date: now.addingTimeInterval(-60)))
        try context.save()

        #expect(try ExpenseSuggestionHistory.newestMatch(for: "coffee", requiringTag: true, in: context)?.amount == 4)
        #expect(try ExpenseSuggestionHistory.newestMatch(for: "coffee", in: context)?.amount == 4)
        #expect(try ExpenseSuggestionHistory.recentDistinctMatches(for: "coffee", limit: 3, in: context).count == 1)
    }

    @Test @MainActor
    func pagesPastRepeatedNamesToFindNewestDistinctMatches() throws {
        let container = try SageModelContainer.make(for: .test)
        let context = container.mainContext
        let newest = Date(timeIntervalSince1970: 1_800_000_000)
        for index in 0..<40 {
            context.insert(Expense(name: "Coffee", amount: Double(index), date: newest.addingTimeInterval(Double(-index))))
        }
        context.insert(Expense(name: "Coffee Shop", amount: 10, date: newest.addingTimeInterval(-41)))
        context.insert(Expense(name: "Coffee Bar", amount: 8, date: newest.addingTimeInterval(-42)))
        try context.save()

        let matches = try ExpenseSuggestionHistory.recentDistinctMatches(for: "coffee", limit: 3, in: context)
        #expect(matches.map(\.name) == ["Coffee", "Coffee Shop", "Coffee Bar"])
        #expect(matches.first?.amount == 0)
    }

    @Test @MainActor
    func findsOlderTaggedExactMatchPastFirstPage() throws {
        let container = try SageModelContainer.make(for: .test)
        let context = container.mainContext
        let newest = Date(timeIntervalSince1970: 1_800_000_000)
        let tag = ExpenseTag.dining
        context.insert(tag)
        for index in 0..<40 {
            context.insert(Expense(name: "Coffee", amount: 5, date: newest.addingTimeInterval(Double(-index))))
        }
        context.insert(Expense(name: "Coffee Shop", amount: 5, date: newest.addingTimeInterval(-40), tags: [tag]))
        context.insert(Expense(name: "Coffee", amount: 5, date: newest.addingTimeInterval(-41), tags: [tag]))
        try context.save()

        let match = try ExpenseSuggestionHistory.newestMatch(for: "COFFEE", requiringTag: true, in: context)
        #expect(match?.name == "Coffee")
        #expect(match?.tags?.first?.id == tag.id)
    }

    @Test @MainActor
    func categoryInferenceSkipsMoreThanFiftyNewerPartialMatches() throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        store.addExpense(Expense(name: "Café", amount: 5, category: .needs, date: .distantPast))
        for index in 0..<60 {
            store.addExpense(Expense(name: "Cafe \(index)", amount: 5, category: .wants))
        }
        try store.save()
        #expect(try store.inferredCategory(forName: " Cafe ", tagID: nil) == .needs)
    }
}
