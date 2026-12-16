import Testing

@Suite("Dashboard widget order")
@MainActor
struct DashboardWidgetOrderTests {
    @Test(arguments: ["needs", "wants", "savings"])
    func repairsSavedOrderKeepingTheFirstLegacyCategoryPosition(first: String) {
        let saved = ["recentExpenses", "removedWidget", first, "monthlyOverview", "expenseCalendar", "recentExpenses", "categories"]
        let resolved = DashboardWidget.resolvedOrder(saved, defaultOrder: DashboardWidget.defaultOrder(isPad: false))
        #expect(resolved == [.recentExpenses, .categories, .expenseCalendar, .upcomingRecurring, .thisWeek, .mostSpentTags, .spendingTrends])
    }

    @Test(arguments: [false, true])
    func upgradesThePreviousDefaultWithoutReorderingCustomDashboards(isPad: Bool) {
        let defaults = DashboardWidget.defaultOrder(isPad: isPad)
        let previous = (isPad ? defaults : DashboardWidget.allCases).filter { $0 != .thisWeek && $0 != .spendingTrends }
        let saved = ["monthlyOverview"] + previous.map(\.rawValue)
        #expect(DashboardWidget.resolvedOrder(saved, defaultOrder: defaults) == defaults)

        let custom = Array(previous.reversed())
        let upgraded = DashboardWidget.resolvedOrder(custom.map(\.rawValue) + ["monthlyOverview"], defaultOrder: defaults)
        #expect(upgraded == custom + [.thisWeek, .spendingTrends])
        #expect(DashboardWidget.resolvedOrder(upgraded.map(\.rawValue), defaultOrder: defaults) == upgraded)
    }

    @Test
    func promotesUpcomingExpensesOnlyForThePreviousPhoneDefault() {
        let defaults = DashboardWidget.defaultOrder(isPad: false)
        let saved = ["categories", "thisWeek", "expenseCalendar", "mostSpentTags", "upcomingRecurring", "recentExpenses"]
        let updated = DashboardWidget.resolvedOrder(saved, defaultOrder: defaults)
        #expect(updated.prefix(2) == [.categories, .upcomingRecurring])
        let custom = Array(saved.reversed())
        #expect(DashboardWidget.resolvedOrder(custom, defaultOrder: defaults).map(\.rawValue) == custom + ["spendingTrends"])
    }

    @Test(arguments: [false, true])
    func appendsTrendsOnceAndKeepsItsSavedPosition(isPad: Bool) {
        let defaults = DashboardWidget.defaultOrder(isPad: isPad)
        let previous = defaults.filter { $0 != .spendingTrends }
        #expect(defaults == previous + [.spendingTrends])
        #expect(DashboardWidget.resolvedOrder(previous.map(\.rawValue), defaultOrder: defaults) == defaults)
        let moved = [.spendingTrends] + previous
        #expect(DashboardWidget.resolvedOrder(moved.map(\.rawValue), defaultOrder: defaults) == moved)
    }

    @Test(arguments: [false, true])
    func missingOrObsoletePreferencesUseDeviceDefault(isPad: Bool) {
        #expect(DashboardWidget.resolvedOrder([], defaultOrder: DashboardWidget.defaultOrder(isPad: isPad)) == DashboardWidget.defaultOrder(isPad: isPad))
        #expect(DashboardWidget.resolvedOrder(["obsolete"], defaultOrder: DashboardWidget.defaultOrder(isPad: isPad)) == DashboardWidget.defaultOrder(isPad: isPad))
    }
}
