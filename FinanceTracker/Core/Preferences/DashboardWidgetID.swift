import Foundation

/// Stable preference identifiers, independent of a widget's rendering style.
enum DashboardWidgetID: String, CaseIterable, Identifiable {
    case monthlyOverview, categories, expenseCalendar
    case mostSpentTags, upcomingRecurring, recentExpenses

    var id: String { rawValue }

    /// The two-column dashboard splits this same order into its columns,
    /// so one default serves both the single- and two-column layouts.
    static let defaultOrder: [Self] = [
        .monthlyOverview, .categories, .upcomingRecurring,
        .recentExpenses, .expenseCalendar, .mostSpentTags,
    ]

    static func resolvedOrder(_ saved: [String], defaultOrder: [Self] = Self.defaultOrder) -> [Self] {
        var seen = Set<Self>()
        // Collapse previously separate categories at their first saved position.
        let migrated = saved.compactMap { value -> Self? in
            switch value {
            case "needs", "wants", "savings": .categories
            default: Self(rawValue: value)
            }
        }
        return (migrated + defaultOrder)
            .filter { seen.insert($0).inserted }
    }
}
