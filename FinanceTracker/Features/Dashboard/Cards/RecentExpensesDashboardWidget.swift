import SwiftUI
import SwiftData
import SageKit

struct RecentExpensesDashboardWidget: View {
    @Environment(AppRouter.self) var appRouter
    
    @Query var recentExpenses: [Expense]
    let selectedMonth: Date
    let embedsList: Bool
    @State private var rowHeights: [PersistentIdentifier: CGFloat] = [:]

    init(
        selectedMonth: Date = .now,
        embedsList: Bool = false
    ) {
        _recentExpenses = expenseQuery(for: selectedMonth, limit: 5)
        self.selectedMonth = selectedMonth
        self.embedsList = embedsList
    }

    var body: some View {
        if !recentExpenses.isEmpty {
            Section {
                if embedsList {
                    List {
                        ExpenseList(expenses: recentExpenses) { id, height in
                            rowHeights[id] = height
                        }
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }
                    .listStyle(.plain)
                    .environment(\.defaultMinListRowHeight, 44)
                    .listRowSpacing(0)
                    .contentMargins(0, for: .scrollContent)
                    .scrollContentBackground(.hidden)
                    .scrollDisabled(true)
                    .frame(height: listHeight)
                } else {
                    ExpenseList(expenses: recentExpenses)
                }
            } header: {
                HStack(alignment: .firstTextBaseline) {
                    Text("Recent Expenses")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    Spacer()
                    Button("Show All") {
                        appRouter.showExpenses(for: selectedMonth)
                    }
                    .accessibilityIdentifier("show-all-expenses-button")
                    .font(.subheadline)
                }
            }
        }
    }

    // A List needs an explicit height inside the dashboard ScrollView. Measure
    // its row content so the card also fits larger text and shrinks on deletion.
    private var listHeight: CGFloat {
        recentExpenses.reduce(0) { height, expense in
            let contentHeight = rowHeights[expense.persistentModelID] ?? 48
            return height + max(44, contentHeight + 12)
        }
    }
}

#Preview {
    List {
        RecentExpensesDashboardWidget(selectedMonth: .now)
            .environmentInjection()
    }
}
