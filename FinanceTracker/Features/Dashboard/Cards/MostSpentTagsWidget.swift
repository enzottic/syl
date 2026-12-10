import SwiftUI
import SwiftData
import SageKit

struct MostSpentTagsWidget: View {
    @Query private var monthlyExpenses: [Expense]

    private var hasTaggedExpenses: Bool {
        monthlyExpenses.contains { expense in
            (expense.tags ?? []).contains { !$0.isDeleted }
        }
    }

    init(selectedMonth: Date) {
        _monthlyExpenses = expenseQuery(for: selectedMonth)
    }

    var body: some View {
        if hasTaggedExpenses {
            Section {
                TopSpendingBreakdown(
                    expenses: monthlyExpenses,
                    accentColor: .sage,
                    maximumRows: 3,
                    includesUntaggedExpenses: false
                )
            } header: {
                Text("Top Tags")
                    .font(.subheadline)
                    .fontWeight(.semibold)
            }
        }
    }
}

#Preview {
    MostSpentTagsWidget(selectedMonth: .now)
        .environmentInjection()
}

#Preview("Empty State") {
    MostSpentTagsWidget(selectedMonth: .now)
        .environmentInjection(empty: true)
}
