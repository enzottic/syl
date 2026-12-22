import WidgetKit
import SwiftUI
import AppIntents
import SageKit

@main
struct SageWidgetBundle: WidgetBundle {
    init() {
        AppIntentDependencies.register()
    }

    var body: some Widget {
        AddExpenseWidget()
        MonthlyOverviewWidget()
        BudgetWidget()
        CategorySpotlightWidget()
        ThisWeekWidget()
        UpcomingExpensesWidget()
        RecentExpensesWidget()
        SpendingTrendsWidget()
        ExpenseCalendarWidget()
        TopTagsWidget()
    }
}

struct WidgetAppIntentsPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] {
        [SageKitPackage.self]
    }
}
