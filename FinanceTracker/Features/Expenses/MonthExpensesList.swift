import SwiftUI
import SwiftData
import SageKit

struct MonthExpensesList: View {
    @Query private var expenses: [Expense]
    let searchText: String

    init(month: Date, searchText: String = "") {
        _expenses = Query(ExpenseFetchDescriptors.month(month))
        self.searchText = searchText
    }
    
    private var filteredExpenses: [Expense] {
        if searchText.isEmpty { return expenses }
        return expenses.filter { expense in
            expense.name.localizedCaseInsensitiveContains(searchText)
            || expense.note.localizedCaseInsensitiveContains(searchText)
            || (expense.tags ?? []).contains { $0.name.localizedCaseInsensitiveContains(searchText) }
        }
    }
    
    var body: some View {
        let matches = filteredExpenses
        if matches.isEmpty {
            ContentUnavailableView(
                searchText.isEmpty ? "No expenses for this month" : "No matching expenses",
                systemImage: searchText.isEmpty ? "receipt" : "magnifyingglass"
            )
        } else {
            List { ExpenseList(expenses: matches, groupedByDay: true) }
                .scrollContentBackground(.hidden)
        }
    }
}

#Preview {
    @Previewable @State var month = Date()

    NavigationStack {
        MonthExpensesList(month: month)
    }
    .environmentInjection()
}
