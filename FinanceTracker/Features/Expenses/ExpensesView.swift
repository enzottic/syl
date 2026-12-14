import SwiftUI
import SageKit

struct ExpensesView: View {
    @Environment(AppRouter.self) private var appRouter

    @State private var showsMonthPicker = false

    var body: some View {
        @Bindable var appRouter = appRouter
        let month = appRouter.expensesMonth
        NavigationStack(path: $appRouter.expensesPath) {
            MonthExpensesList(month: month, searchText: appRouter.expensesSearch)
                .frame(maxWidth: .infinity)
                .background(.sageBackground)
                .navigationTitle(month.formatted(.dateTime.month(.wide).year()))
                .navigationBarTitleDisplayMode(.inline)
                .searchable(text: $appRouter.expensesSearch, prompt: "Search expenses")
                .detailRouteDestinations(in: .expenses)
                .toolbar {
                    ToolbarItem(placement: .title) {
                        monthTitle
                            .font(.headline)
                    }
                    SageToolbar(month: $appRouter.expensesMonth)
                }
                .gradientBackground()
                .sheet(isPresented: $showsMonthPicker) {
                    MonthPicker(month: month, allowsFutureMonths: true) {
                        appRouter.expensesMonth = $0
                    }
                }
        }
    }

    private var monthTitle: some View {
        Button {
            showsMonthPicker = true
        } label: {
            HStack(spacing: 8) {
                Text(appRouter.expensesMonth, format: .dateTime.month(.wide).year())
                Image(systemName: "chevron.down")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Choose month")
        .accessibilityIdentifier("expenses-month-picker")
    }
}


#Preview {
    ExpensesView()
        .environmentInjection()
}
