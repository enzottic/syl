import SwiftUI
import SageKit

enum SageTab: Hashable {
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

struct SageToast: Equatable {
    enum Kind: Equatable { case progress, success, error }
    let id = UUID()
    let message: String
    let kind: Kind

    var accessibilityPrefix: String {
        switch kind {
        case .progress: "In progress"
        case .success: "Success"
        case .error: "Error"
        }
    }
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
