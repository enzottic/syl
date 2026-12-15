#if DEBUG
import Foundation
import SwiftData
import Testing
@testable import SageKit

@Suite("Preview fixtures")
struct PreviewFixturesTests {
    @Test @MainActor
    func previewSeedingPreservesTheBudgetAndOnboardingState() throws {
        let budget = MonthlyBudget(defaults: SagePreferences.defaults)
        let defaults = UserDefaults.standard
        let key = "hasOpenedAppOnce"
        let original = defaults.object(forKey: key)
        defer { defaults.set(original, forKey: key) }
        defaults.set(false, forKey: key)

        let container = try SageModelContainer.makePreview()

        #expect(try container.mainContext.fetchCount(FetchDescriptor<Expense>()) > 0)
        #expect(MonthlyBudget(defaults: SagePreferences.defaults) == budget)
        #expect(defaults.object(forKey: key) as? Bool == false)
    }
}
#endif
