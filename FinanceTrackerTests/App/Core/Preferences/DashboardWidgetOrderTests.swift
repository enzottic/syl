import Testing

@Suite("Dashboard widget order")
@MainActor
struct DashboardWidgetOrderTests {
    @Test
    func repairsSavedOrderWithoutLosingUserPositions() {
        let saved = ["recentExpenses", "removedWidget", "needs", "recentExpenses", "savings"]
        let resolved = DashboardWidgetID.resolvedOrder(saved)
        #expect(resolved == [.recentExpenses, .categories, .monthlyOverview,
                             .upcomingRecurring, .expenseCalendar, .mostSpentTags])
        #expect(Set(resolved) == Set(DashboardWidgetID.allCases))
    }

    @Test(arguments: ["needs", "wants", "savings"])
    func mergesLegacyCategoriesAtTheirFirstPosition(first: String) {
        let saved = ["expenseCalendar", first, "monthlyOverview", "needs", "wants", "savings", "categories"]
        let resolved = DashboardWidgetID.resolvedOrder(saved)
        #expect(Array(resolved.prefix(3)) == [.expenseCalendar, .categories, .monthlyOverview])
        #expect(resolved.filter { $0 == .categories }.count == 1)
        #expect(DashboardWidgetID.resolvedOrder(resolved.map(\.rawValue)) == resolved)
    }

    @Test
    func missingOrObsoletePreferencesUseDefault() {
        #expect(DashboardWidgetID.resolvedOrder([]) == DashboardWidgetID.defaultOrder)
        #expect(DashboardWidgetID.resolvedOrder(["obsolete"]) == DashboardWidgetID.defaultOrder)
    }
}
