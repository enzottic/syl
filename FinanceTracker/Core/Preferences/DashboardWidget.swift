import Foundation
import UIKit

/// Dashboard widgets and their stable preference identifiers.
enum DashboardWidget: String, CaseIterable, Identifiable {
    case categories, thisWeek, expenseCalendar
    case mostSpentTags, upcomingRecurring, recentExpenses, spendingTrends

    var id: String { rawValue }

    static var defaultOrder: [Self] {
        defaultOrder(isPad: UIDevice.current.userInterfaceIdiom == .pad)
    }

    static func defaultOrder(isPad: Bool) -> [Self] {
        isPad
            ? [.categories, .thisWeek, .expenseCalendar, .recentExpenses, .mostSpentTags, .upcomingRecurring, .spendingTrends]
            : [.categories, .upcomingRecurring, .thisWeek, .expenseCalendar, .mostSpentTags, .recentExpenses, .spendingTrends]
    }

    static func resolvedOrder(_ saved: [String], defaultOrder: [Self] = Self.defaultOrder) -> [Self] {
        var seen = Set<Self>()
        // Collapse previously separate categories at their first saved position.
        let migrated = saved.compactMap { value -> Self? in
            switch value {
            case "needs", "wants", "savings": .categories
            default: Self(rawValue: value)
            }
        }
        // Defaults are saved too. Only upgrade known default layouts, not custom orders.
        let previous = (defaultOrder == Self.defaultOrder(isPad: false) ? allCases : defaultOrder)
            .filter { $0 != .spendingTrends }
        if migrated == previous || migrated == previous.filter({ $0 != .thisWeek }) { return defaultOrder }
        return (migrated + defaultOrder)
            .filter { seen.insert($0).inserted }
    }
}
