import SwiftUI
import SwiftData
import SageKit

struct RecentExpensesDashboardWidget: View {
    @Environment(AppRouter.self) private var appRouter

    let recentExpenses: [Expense]
    let selectedMonth: Date

    var body: some View {
        DashboardPair {
            DashboardCardHeader(.recentExpenses)
        } trailing: {
            Button {
                appRouter.navigate(to: .expenses(selectedMonth))
            } label: {
                Text("Show All")
                    .font(DashboardCardStyle.action)
                    .foregroundStyle(.sageTint)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.vertical, -10)
            .accessibilityIdentifier("show-all-expenses-button")
        }
        DashboardExpenseList(expenses: recentExpenses)
    }
}

struct DashboardExpenseList: View {
    let expenses: [Expense]
    @State private var rowHeights: [PersistentIdentifier: CGFloat] = [:]

    var body: some View {
        List {
            ExpenseList(expenses: expenses, rowStyle: .dashboard) { id, height in
                if (rowHeights[id] ?? DashboardCardStyle.rowHeight) != height {
                    rowHeights[id] = height
                }
            }
            .navigationLinkIndicatorVisibility(.hidden)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, DashboardCardStyle.rowHeight)
        .listRowSpacing(0)
        .contentMargins(0, for: .scrollContent)
        .scrollContentBackground(.hidden)
        // Disabling the list also disables native swipe actions on its rows.
        .scrollBounceBehavior(.basedOnSize, axes: .vertical)
        .frame(height: listHeight)
    }

    // A List needs an explicit height inside the dashboard ScrollView. Measure
    // its row content so the card also fits larger text and shrinks on deletion.
    private var listHeight: CGFloat {
        expenses.reduce(0) { height, expense in
            height + max(DashboardCardStyle.rowHeight, rowHeights[expense.persistentModelID] ?? 0)
        }
    }
}
