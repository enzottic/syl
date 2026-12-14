import SwiftUI
import SageKit

@Observable
@MainActor
final class AppRouter {
    var selectedTab: SageTab = .home

    var homePath: [AppRoute] = []
    var expensesPath: [AppRoute] = []
    var expensesMonth: Date = .now
    var expensesSearch = ""
    var entry: ExpenseEntryRequest?
    var toast: SageToast?

    private var dismissTask: Task<Void, Never>?

    enum Destination: Equatable {
        case home
        case expenses(Date, opening: Expense? = nil)

        var tab: SageTab {
            switch self {
            case .home: .home
            case .expenses: .expenses
            }
        }
    }

    var pendingNavigation: Destination?

    func addExpense(copying expense: Expense? = nil) {
        guard entry == nil else { return }
        entry = ExpenseEntryRequest(expense: expense)
    }

    func navigate(to destination: Destination) {
        selectedTab = destination.tab
        let path = selectedTab == .home ? homePath : expensesPath
        // Let the destination tab's editor decide whether its draft can be replaced.
        if case .expenseDetail(let editing) = path.last {
            if case .expenses(_, let requested?) = destination, requested == editing { return }
            pendingNavigation = destination
        } else {
            finishNavigation(to: destination)
        }
    }

    func finishNavigation(to destination: Destination) {
        switch destination {
        case .home:
            homePath.removeAll()
        case .expenses(let month, let expense):
            expensesMonth = month
            expensesSearch = ""
            expensesPath = expense.map { [.expenseDetail($0)] } ?? []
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
