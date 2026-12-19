import SwiftUI
import SageKit

@Observable
@MainActor
final class AppRouter {
    let isPad = UIDevice.current.userInterfaceIdiom == .pad
    var selectedTab: SageTab = .home

    var homePath: [AppRoute] = []
    var expensesPath: [AppRoute] = []
    var settingsPath: [SettingsPage] = []
    var expensesMonth: Date = .now
    var expensesSearch = ""
    var editSheet: Expense?
    var entry: ExpenseEntryRequest?
    var toast: SageToast?

    private var dismissTask: Task<Void, Never>?

    enum Destination: Equatable {
        case home
        case expenses(Date, opening: Expense? = nil)
        case settings(SettingsPage)

        var tab: SageTab {
            switch self {
            case .home: .home
            case .expenses: .expenses
            case .settings: .settings
            }
        }
    }

    var pendingNavigation: Destination?

    func addExpense(copying expense: Expense? = nil) {
        guard entry == nil, editSheet == nil else { return }
        entry = ExpenseEntryRequest(expense: expense)
    }

    func navigate(to destination: Destination) {
        let lastRoute: AppRoute? = switch destination {
        case .home: homePath.last
        case .expenses: expensesPath.last
        case .settings: nil
        }
        let editing: Expense
        if let editSheet {
            // Leave the originating tab in place until the sheet accepts the navigation.
            editing = editSheet
        } else if case .expenseDetail(let expense) = lastRoute {
            selectedTab = destination.tab
            editing = expense
        } else {
            finishNavigation(to: destination)
            return
        }
        if case .expenses(_, let requested?) = destination, requested == editing { return }
        pendingNavigation = destination
    }

    func finishNavigation(to destination: Destination) {
        selectedTab = destination.tab
        switch destination {
        case .home:
            editSheet = nil
            homePath.removeAll()
        case .expenses(let month, let expense):
            expensesMonth = month
            expensesSearch = ""
            if isPad {
                expensesPath.removeAll()
                editSheet = expense
            } else {
                expensesPath = expense.map { [.expenseDetail($0)] } ?? []
            }
        case .settings(let page):
            editSheet = nil
            settingsPath = [page]
        }
    }

    func showToast(_ toast: SageToast) {
        dismissTask?.cancel()
        // The presenting view owns animation so it can honor Reduce Motion.
        self.toast = toast

        guard toast.kind != .progress else { return }

        dismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self.toast = nil
        }
    }
}
