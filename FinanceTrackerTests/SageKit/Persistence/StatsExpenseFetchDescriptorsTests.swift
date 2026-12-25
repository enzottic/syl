import Foundation
import SwiftData
import Testing
@testable import SageKit

@Suite("Stats expense queries")
struct StatsExpenseFetchDescriptorsTests {
    @Test @MainActor
    func windowRespectsItsBoundsAndTagFilter() throws {
        let container = try SageModelContainer.make(for: .test)
        let context = container.mainContext
        let dining = ExpenseTag.dining
        let shopping = ExpenseTag.shopping
        context.insert(dining)
        context.insert(shopping)

        let window = DateInterval(start: Date(timeIntervalSince1970: 1_735_689_600), duration: 86_400)
        for (name, date, tag) in [
            ("Before", window.start - 1, dining), ("First moment", window.start, dining),
            ("Last moment", window.end - 1, shopping), ("After", window.end, dining)
        ] {
            context.insert(Expense(name: name, amount: 1, date: date, tags: [tag]))
        }
        try context.save()

        let all = try context.fetch(StatsExpenseFetchDescriptors.window(in: window))
        #expect(all.map(\.name) == ["Last moment", "First moment"])
        let tagged = try context.fetch(StatsExpenseFetchDescriptors.window(in: window, tagID: dining.id))
        #expect(tagged.map(\.name) == ["First moment"])
    }
}
