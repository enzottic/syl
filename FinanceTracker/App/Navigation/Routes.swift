import SwiftUI
import SageKit

enum SageTab: Equatable, Hashable {
    case home
    case expenses
    case stats
    case settings
    case search
}

enum AppRoute: Hashable {
    case expenseDetail(Expense)
    case categoryDetail(ExpenseCategory, Date)
}

struct ExpenseEntryRequest: Identifiable {
    let id = UUID()
    var expense: Expense?
    var receiptData: Data?
}

struct SageToast {
    enum Kind: Equatable { case progress, success, error }
    let message: String
    let kind: Kind
}

extension View {
    func detailRouteDestinations(in tab: SageTab) -> some View {
        navigationDestination(for: AppRoute.self) { route in
            switch route {
            case .expenseDetail(let expense):
                EditExpenseView(expense: expense, tab: tab)
            case .categoryDetail(let category, let month):
                CategoryDetailView(category: category, month: month)
            }
        }
    }
}
