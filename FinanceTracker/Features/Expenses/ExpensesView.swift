import SwiftUI
import SageKit

struct ExpensesView: View {
    @Environment(AppRouter.self) private var appRouter

    var body: some View {
        @Bindable var appRouter = appRouter
        let month = appRouter.expensesMonth
        NavigationStack(path: $appRouter.expensesPath) {
            MonthExpensesList(month: month, searchText: appRouter.expensesSearch)
                // The empty state is only as tall as its text, and the background fits its content.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(month.formatted(.dateTime.month(.wide).year()))
                .navigationBarTitleDisplayMode(.inline)
                #if os(macOS)
                .toolbar(removing: .title)
                #endif
                .searchable(text: $appRouter.expensesSearch, prompt: "Search expenses")
                .detailRouteDestinations(in: .expenses)
                .toolbar {
                    ToolbarItem(placement: .title) {
                        MonthPickerButton(month: $appRouter.expensesMonth)
                            .accessibilityIdentifier("expenses-month-picker")
                    }
                    SageToolbar(month: $appRouter.expensesMonth)
                }
                .gradientBackground()
        }
    }
}

#Preview {
    ExpensesView()
        .environmentInjection()
}
