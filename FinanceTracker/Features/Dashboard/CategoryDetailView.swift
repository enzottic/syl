import SwiftUI
import SwiftData
import SageKit

struct CategoryDetailView: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.categoryColors) private var categoryColors
    
    let category: ExpenseCategory
    let month: Date

    @Query private var monthExpenses: [Expense]

    init(category: ExpenseCategory, month: Date) {
        self.category = category
        self.month = month

        _monthExpenses = Query(ExpenseFetchDescriptors.month(month))
    }

    var body: some View {
        let expenses = monthExpenses.filter { $0.category == category }
        List {
            Section {
                VStack(spacing: 12) {
                    Text("Spending")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(expenses.total.currencyString(code: config.ledgerCurrencyCode))
                        .font(.largeTitle.bold())
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .listRowBackground(Color.clear)
            }

            if !expenses.isEmpty {
                Section {
                    TopSpendingBreakdown(
                        rows: TagSpending.ranked(in: expenses, includeUntagged: true),
                        accentColor: category.color(in: categoryColors)
                    )
                } header: {
                    Text("Top Tags")
                        .font(.subheadline)
                }
            }

            Section {
                ExpenseList(expenses: expenses)
            } header: {
                Text("Recent Purchases")
                    .font(.subheadline)
            }
        }
        .navigationTitle(category.rawValue)
        .navigationSubtitle(month.formatted(.dateTime.month(.wide).year()))
        .navigationBarTitleDisplayMode(.large)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .background(.sageBackground)
        .gradientBackground(color: category.color(in: categoryColors))
    }
}

#Preview {
    NavigationStack {
        CategoryDetailView(category: .wants, month: .now)
    }
    .environmentInjection()
}
