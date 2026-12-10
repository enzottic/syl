import SwiftUI
import SageKit

enum SageTab: Hashable {
    case home
    case expenses
    case stats
    case settings
    case search
}

/// Destinations pushed onto a tab's navigation stack. Shared across tabs because
/// pushes originate from shared components (e.g. `ExpenseList`).
enum AppRoute: Hashable {
    case expenseDetail(Expense)                     // drill-down / edit
    case categoryDetail(ExpenseCategory, Date)      // category budget breakdown, for the given month
}

/// Modally presented flows, hosted once at `RootTabView` so they appear above any tab.
enum SageSheet: Identifiable, Hashable {
    case addExpense(
        Expense?,
        receiptData: Data? = nil,
        presentationID: UUID = UUID()
    )

    var id: UUID {
        switch self {
        case .addExpense(_, _, let presentationID): presentationID
        }
    }
}

/// External URLs the app can open. Unknown hosts return `nil`.
enum SageDeepLink {
    case addExpense

    init?(url: URL) {
        guard url.scheme == "sage" || url.scheme == "sage-dev" else { return nil }
        switch url.host {
        case "add-expense":
            self = .addExpense
        default: return nil
        }
    }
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

extension Binding where Value == Bool {
    /// Presents an alert or sheet while an optional value is non-nil and clears it on dismiss.
    init<Wrapped>(isPresent value: Binding<Wrapped?>) {
        self.init(
            get: { value.wrappedValue != nil },
            set: { if !$0 { value.wrappedValue = nil } }
        )
    }
}

extension View {
    /// Registers every `AppRoute` destination once. Applied at each navigation stack root
    /// in place of duplicated `.navigationDestination` blocks.
    func detailRouteDestinations() -> some View {
        navigationDestination(for: AppRoute.self) { route in
            switch route {
            case .expenseDetail(let expense):
                EditExpenseView(expense: expense)
            case .categoryDetail(let category, let month):
                CategoryDetailView(category: category, month: month)
            }
        }
    }
}
