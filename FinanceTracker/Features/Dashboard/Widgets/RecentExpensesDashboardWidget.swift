import SwiftUI
import SwiftData
import SageKit

struct RecentExpensesDashboardWidget: View {
    @Environment(AppRouter.self) private var appRouter
    @State private var listTop: CGFloat?

    let recentExpenses: [Expense]
    let selectedMonth: Date
    let neighborBottom: CGFloat?

    private var availableHeight: CGFloat {
        guard let listTop, let neighborBottom else { return 0 }
        return max(0, neighborBottom - listTop)
    }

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
        DashboardExpenseList(expenses: recentExpenses, minimumRows: 5, availableHeight: availableHeight)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .named(DashboardCardStyle.columnSpace)).minY
            } action: { listTop = $0 }
    }
}

struct DashboardExpenseList: View {
    let expenses: [Expense]
    var minimumRows = 0
    var availableHeight: CGFloat?
    @State private var rowHeights: [PersistentIdentifier: CGFloat] = [:]

    var body: some View {
        let rows = fittedRows
        List {
            ExpenseList(expenses: rows.expenses, rowStyle: .dashboard) { id, height in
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
        .frame(height: rows.height)
        .overlay {
            // Measure the next row at the list's width before adding it, including wrapped text.
            if let next = rows.candidate {
                ExpenseRowItem(expense: next, style: .dashboard)
                    .fixedSize(horizontal: false, vertical: true)
                    .hidden()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                        rowHeights[next.persistentModelID] = $0
                    }
                    .id(next.persistentModelID)
            }
        }
    }

    private var fittedRows: (expenses: [Expense], height: CGFloat, candidate: Expense?) {
        var height: CGFloat = 0
        for (index, expense) in expenses.enumerated() {
            let measured = rowHeights[expense.persistentModelID]
            let rowHeight = max(DashboardCardStyle.rowHeight, measured ?? 0)
            if let availableHeight, index >= minimumRows,
               measured == nil || height + rowHeight > availableHeight {
                let canFit = height + DashboardCardStyle.rowHeight <= availableHeight
                return (Array(expenses.prefix(index)), height, canFit ? expense : nil)
            }
            height += rowHeight
        }
        return (expenses, height, nil)
    }
}
