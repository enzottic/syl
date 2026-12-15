import Testing

@Suite("Dashboard widget order")
@MainActor
struct DashboardWidgetOrderTests {
    @Test
    func repairsSavedOrderWithoutLosingUserPositions() {
        let saved = ["recentExpenses", "removedWidget", "needs", "monthlyOverview", "recentExpenses", "savings"]
        let resolved = DashboardWidget.resolvedOrder(saved, defaultOrder: DashboardWidget.defaultOrder(isPad: false))
        #expect(resolved == [.recentExpenses, .categories, .thisWeek, .expenseCalendar, .mostSpentTags, .upcomingRecurring])
        #expect(Set(resolved) == Set(DashboardWidget.allCases))
    }

    @Test(arguments: [false, true])
    func upgradesThePreviousDefaultWithoutReorderingCustomDashboards(isPad: Bool) {
        let defaults = DashboardWidget.defaultOrder(isPad: isPad)
        let previous = defaults.filter { $0 != .thisWeek }
        let saved = ["monthlyOverview"] + previous.map(\.rawValue)
        #expect(DashboardWidget.resolvedOrder(saved, defaultOrder: defaults) == defaults)

        let custom = Array(previous.reversed())
        let upgraded = DashboardWidget.resolvedOrder(custom.map(\.rawValue) + ["monthlyOverview"], defaultOrder: defaults)
        #expect(upgraded == custom + [.thisWeek])
        #expect(DashboardWidget.resolvedOrder(upgraded.map(\.rawValue), defaultOrder: defaults) == upgraded)
    }

    @Test(arguments: ["needs", "wants", "savings"])
    func mergesLegacyCategoriesAtTheirFirstPosition(first: String) {
        let saved = ["expenseCalendar", first, "monthlyOverview", "needs", "wants", "savings", "categories"]
        let resolved = DashboardWidget.resolvedOrder(saved)
        #expect(Array(resolved.prefix(2)) == [.expenseCalendar, .categories])
        #expect(resolved.filter { $0 == .categories }.count == 1)
        #expect(DashboardWidget.resolvedOrder(resolved.map(\.rawValue)) == resolved)
    }

    @Test(arguments: [false, true])
    func missingOrObsoletePreferencesUseDeviceDefault(isPad: Bool) {
        #expect(DashboardWidget.resolvedOrder([], defaultOrder: DashboardWidget.defaultOrder(isPad: isPad)) == DashboardWidget.defaultOrder(isPad: isPad))
        #expect(DashboardWidget.resolvedOrder(["obsolete"], defaultOrder: DashboardWidget.defaultOrder(isPad: isPad)) == DashboardWidget.defaultOrder(isPad: isPad))
    }
}
