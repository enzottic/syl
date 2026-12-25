import SwiftUI
import SwiftData
import SageKit

struct MonthExpensesList: View {
    @Query private var expenses: [Expense]
    let searchText: String

    init(month: Date, searchText: String = "") {
        _expenses = Query(ExpenseFetchDescriptors.month(month))
        // Accepting a keyboard suggestion adds a trailing space.
        self.searchText = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    private var filteredExpenses: [Expense] {
        if searchText.isEmpty { return expenses }
        return expenses.filter { expense in
            expense.name.localizedStandardContains(searchText)
            || expense.note.localizedStandardContains(searchText)
            || (expense.tags ?? []).contains { $0.name.localizedStandardContains(searchText) }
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
            SageList { ExpenseList(expenses: matches, groupedByDay: true) }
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
