import Testing

@Suite("Dashboard widget order")
@MainActor
struct DashboardWidgetOrderTests {
    @Test(arguments: ["needs", "wants", "savings"])
    func repairsSavedOrderKeepingTheFirstLegacyCategoryPosition(first: String) {
        let saved = ["recentExpenses", "removedWidget", first, "monthlyOverview", "expenseCalendar", "recentExpenses", "categories"]
        let resolved = DashboardWidget.resolvedOrder(saved, defaultOrder: DashboardWidget.defaultOrder(isPad: false))
        #expect(resolved == [.recentExpenses, .categories, .expenseCalendar, .thisWeek, .mostSpentTags, .upcomingRecurring])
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

    @Test(arguments: [false, true])
    func missingOrObsoletePreferencesUseDeviceDefault(isPad: Bool) {
        #expect(DashboardWidget.resolvedOrder([], defaultOrder: DashboardWidget.defaultOrder(isPad: isPad)) == DashboardWidget.defaultOrder(isPad: isPad))
        #expect(DashboardWidget.resolvedOrder(["obsolete"], defaultOrder: DashboardWidget.defaultOrder(isPad: isPad)) == DashboardWidget.defaultOrder(isPad: isPad))
    }
}
