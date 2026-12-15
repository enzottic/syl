import SwiftUI
import SageKit

enum SageTab: Hashable {
    case home
    case expenses
    case settings
    case search
    case addExpense
}

enum AppRoute: Hashable {
    case expenseDetail(Expense)
    case categoryDetail(ExpenseCategory, Date)
    case comparison(Date)
    case spendingHistory(Date)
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
            case .comparison(let month):
                SpendingComparisonView(month: month)
            case .spendingHistory(let month):
                StatsView(month: month)
            }
        }
    }
}
