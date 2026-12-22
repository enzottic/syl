import SwiftUI

enum SidebarItem: Hashable, CaseIterable {
    case home, expenses, search, recurring, tags

    var title: LocalizedStringKey {
        switch self {
        case .home: "Home"
        case .expenses: "Expenses"
        case .search: "Search"
        case .recurring: "Recurring"
        case .tags: "Tags"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .expenses: "list.bullet"
        case .search: "magnifyingglass"
        case .recurring: "arrow.trianglehead.clockwise"
        case .tags: "tag"
        }
    }
}

extension AppRouter {
    /// Shared screens navigate with tabs and settings pages; the Mac shows both in its sidebar.
    var sidebarItem: SidebarItem {
        get {
            switch selectedTab {
            case .home, .addExpense: .home
            case .expenses: .expenses
            case .search: .search
            case .settings: settingsPath.last == .tags ? .tags : .recurring
            }
        }
        set {
            switch newValue {
            case .home: selectedTab = .home
            case .expenses: selectedTab = .expenses
            case .search: selectedTab = .search
            case .recurring: navigate(to: .settings(.recurringExpenses))
            case .tags: navigate(to: .settings(.tags))
            }
        }
    }
}
