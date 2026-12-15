import Foundation
import UIKit

/// Dashboard widgets and their stable preference identifiers.
enum DashboardWidget: String, CaseIterable, Identifiable {
    case categories, thisWeek, expenseCalendar
    case mostSpentTags, upcomingRecurring, recentExpenses

    var id: String { rawValue }

    static var defaultOrder: [Self] {
        defaultOrder(isPad: UIDevice.current.userInterfaceIdiom == .pad)
    }

    static func defaultOrder(isPad: Bool) -> [Self] {
        isPad
            ? [.categories, .thisWeek, .expenseCalendar, .recentExpenses, .mostSpentTags, .upcomingRecurring]
            : allCases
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
        // Defaults are saved too. Put This Week beside Budget on upgrade, but
        // append it after the user's choices if they customized their order.
        if migrated == defaultOrder.filter({ $0 != .thisWeek }) { return defaultOrder }
        return (migrated + defaultOrder)
            .filter { seen.insert($0).inserted }
    }
}
