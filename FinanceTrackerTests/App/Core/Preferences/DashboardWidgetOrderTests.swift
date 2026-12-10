import Testing

@Suite("Dashboard widget order")
@MainActor
struct DashboardWidgetOrderTests {
    @Test
    func repairsSavedOrderWithoutLosingUserPositions() {
        let saved = ["recentExpenses", "removedWidget", "needs", "recentExpenses", "savings"]
        let resolved = DashboardWidget.resolvedOrder(saved, defaultOrder: DashboardWidget.defaultOrder(isPad: false))
        #expect(resolved == [.recentExpenses, .categories, .monthlyOverview,
                             .expenseCalendar, .mostSpentTags, .upcomingRecurring])
        #expect(Set(resolved) == Set(DashboardWidget.allCases))
    }

    @Test(arguments: ["needs", "wants", "savings"])
    func mergesLegacyCategoriesAtTheirFirstPosition(first: String) {
        let saved = ["expenseCalendar", first, "monthlyOverview", "needs", "wants", "savings", "categories"]
        let resolved = DashboardWidget.resolvedOrder(saved)
        #expect(Array(resolved.prefix(3)) == [.expenseCalendar, .categories, .monthlyOverview])
        #expect(resolved.filter { $0 == .categories }.count == 1)
        #expect(DashboardWidget.resolvedOrder(resolved.map(\.rawValue)) == resolved)
    }

    @Test(arguments: [false, true])
    func missingOrObsoletePreferencesUseDeviceDefault(isPad: Bool) {
        #expect(DashboardWidget.resolvedOrder([], defaultOrder: DashboardWidget.defaultOrder(isPad: isPad)) == DashboardWidget.defaultOrder(isPad: isPad))
        #expect(DashboardWidget.resolvedOrder(["obsolete"], defaultOrder: DashboardWidget.defaultOrder(isPad: isPad)) == DashboardWidget.defaultOrder(isPad: isPad))
    }
}
