import SwiftUI
import SwiftData
import SageKit

struct RecentExpensesDashboardWidget: View {
    @Environment(AppRouter.self) private var appRouter

    let recentExpenses: [Expense]
    let selectedMonth: Date

    var body: some View {
        Section {
            DashboardExpenseList(expenses: recentExpenses)
        } header: {
            HStack(alignment: .firstTextBaseline) {
                Text("Recent Expenses")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Show All") {
                    appRouter.navigate(to: .expenses(selectedMonth))
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("show-all-expenses-button")
                .font(.subheadline)
            }
        }
    }
}

struct DashboardExpenseList: View {
    let expenses: [Expense]
    private static let defaultRowHeight: CGFloat = 48
    @State private var rowHeights: [PersistentIdentifier: CGFloat] = [:]

    var body: some View {
        List {
            ExpenseList(expenses: expenses) { id, height in
                if (rowHeights[id] ?? Self.defaultRowHeight) != height {
                    rowHeights[id] = height
                }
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
        // Disabling the list also disables native swipe actions on its rows.
        .scrollBounceBehavior(.basedOnSize, axes: .vertical)
        .frame(height: listHeight)
    }

    // A List needs an explicit height inside the dashboard ScrollView. Measure
    // its row content so the card also fits larger text and shrinks on deletion.
    private var listHeight: CGFloat {
        expenses.reduce(0) { height, expense in
            let contentHeight = rowHeights[expense.persistentModelID] ?? Self.defaultRowHeight
            return height + max(44, contentHeight + 12)
        }
    }
}
