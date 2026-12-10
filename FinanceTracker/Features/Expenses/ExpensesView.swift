import SwiftUI
import SageKit

struct ExpensesView: View {
    @Environment(AppRouter.self) private var appRouter

    @State private var selectedMonth: Date
    @State private var searchText: String = ""
    @State private var showsMonthPicker = false

    private let calendar = Calendar.current

    private var formattedMonth: String {
        selectedMonth.formatted(.dateTime.month(.wide).year())
    }

    init(month: Date = Date()) {
        _selectedMonth = State(initialValue: month)
    }

    var body: some View {
        @Bindable var appRouter = appRouter
        NavigationStack(path: $appRouter.expensesPath) {
            MonthExpensesList(month: selectedMonth, searchText: searchText)
                .frame(maxWidth: .infinity)
                .background(.sageBackground)
                .navigationTitle(formattedMonth)
                .navigationBarTitleDisplayMode(.inline)
                .searchable(text: $searchText, prompt: "Search expenses")
                .detailRouteDestinations()
                .toolbar {
                    ToolbarItem(placement: .title) {
                        monthTitle
                            .font(.headline)
                    }
                    SageToolbar(
                        onPrevious: {
                            selectedMonth = calendar.date(byAdding: .month, value: -1, to: selectedMonth) ?? selectedMonth
                        },
                        onNext: {
                            selectedMonth = calendar.date(byAdding: .month, value: 1, to: selectedMonth) ?? selectedMonth
                        },
                        onAdd: { appRouter.presentSheet(.addExpense(nil)) }
                    )
                }
                .gradientBackground()
                .sheet(isPresented: $showsMonthPicker) {
                    MonthPicker(month: selectedMonth, allowsFutureMonths: true) {
                        selectedMonth = $0
                    }
                }
                .onChange(of: appRouter.expensesRequestID) { _, _ in
                    selectedMonth = appRouter.expensesMonth
                    searchText = ""
                }
        }
    }

    private var monthTitle: some View {
        Button {
            showsMonthPicker = true
        } label: {
            HStack(spacing: 8) {
                Text(formattedMonth)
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
