//
//  RecentExpensesDashboardWidget.swift
//  FinanceTracker
//
//  Created by Enzo on 7/12/26.
//
import SwiftUI
import SwiftData
import SageKit

struct RecentExpensesDashboardWidget: View {
    @Query var recentExpenses: [Expense]
    @State private var rowHeights: [PersistentIdentifier: CGFloat] = [:]

    private let rowPadding: CGFloat = 8

    init(selectedMonth: Date = .now) {
        _recentExpenses = expenseQuery(for: selectedMonth, limit: 5)
    }

    var body: some View {
        // An embedded List keeps swipe actions inside the dashboard's ScrollView.
        List {
            ExpenseList(expenses: recentExpenses, rowStyle: .regular) { id, height in
                rowHeights[id] = height
            }
            .listRowInsets(EdgeInsets(top: rowPadding, leading: 0, bottom: rowPadding, trailing: 0))
            .listRowBackground(Color.clear)
            .listSectionSeparator(.hidden)
            .navigationLinkIndicatorVisibility(.hidden)
            .alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] }
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 44)
        .contentMargins(0, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .scrollDisabled(true)
        .frame(height: listHeight)
    }

    // A List needs an explicit height inside the dashboard ScrollView. Measure
    // its row content so the card also fits larger text and shrinks on deletion.
    private var listHeight: CGFloat {
        recentExpenses.reduce(0) { height, expense in
            let contentHeight = rowHeights[expense.persistentModelID] ?? 48
            return height + max(44, contentHeight + rowPadding * 2)
        }
    }
}

#Preview {
    NavigationStack {
        RecentExpensesDashboardWidget(selectedMonth: .now)
            .dashboardCard(verticalPadding: 4)
            .padding()
    }
    .environmentInjection()
}
