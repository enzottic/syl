import SageKit
import SwiftData
import SwiftUI

struct SpendingComparisonView: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query private var expenses: [Expense]
    private let month: Date

    init(month: Date) {
        let calendar = Calendar.current
        let interval = calendar.dateInterval(of: .month, for: month)!
        self.month = interval.start
        let previous = calendar.date(byAdding: .month, value: -1, to: interval.start)!
        _expenses = Query(ExpenseFetchDescriptors.range(start: previous, end: interval.end))
    }

    var body: some View {
        let comparison = SpendingComparison(month: month, expenses: expenses, currencyCode: config.ledgerCurrencyCode)
        ScrollView {
            VStack(spacing: 12) {
                card {
                    let current = Calendar.current.isDate(month, equalTo: .now, toGranularity: .month)
                    DashboardCardHeader(title: current ? "Spending so far" : "Total spent")
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 20) { legend(comparison) }
                        VStack(alignment: .leading, spacing: 6) { legend(comparison) }
                    }
                    ComparisonChart(comparison: comparison)
                        .frame(height: horizontalSizeClass == .compact ? 120 : 150)
                    if comparison.change == nil {
                        Text("No expenses recorded for the previous period.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                card(padding: [.horizontal, .top]) {
                    SpendingChanges(comparison: comparison)
                }
                NavigationLink(value: AppRoute.spendingHistory(month)) {
                    card {
                        HStack {
                            Label("Spending History", systemImage: "chart.bar")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Image(systemName: "chevron.forward").foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("spending-history-link")
            }
            .fontDesign(.rounded)
            .frame(maxWidth: 620)
            .padding(16)
            .frame(maxWidth: .infinity)
        }
        .background(.sageBackground)
        .navigationTitle("Spending Breakdown")
        .navigationSubtitle(month.formatted(.dateTime.month(.wide).year()))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("spending-comparison")
    }

    private func card(padding edges: Edge.Set = .all, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) { content() }
            .padding(edges)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.cardBackground, in: .rect(cornerRadius: DashboardCardStyle.cornerRadius))
    }

    @ViewBuilder
    private func legend(_ comparison: SpendingComparison) -> some View {
        let summary = comparison.summary
        legendItem(month, amount: summary.total, previous: false)
        if comparison.change != nil {
            legendItem(comparison.previousMonth, amount: summary.previousTotal, previous: true)
        }
    }

    private func legendItem(_ date: Date, amount: Double, previous: Bool) -> some View {
        HStack(spacing: 6) {
            HStack(spacing: 3) {
                Capsule().frame(width: previous ? 7 : 17, height: 3)
                if previous { Capsule().frame(width: 7, height: 3) }
            }
            .foregroundStyle(previous ? Color.secondary : .sageTint)
            Text(date, format: .dateTime.month(.abbreviated)).foregroundStyle(.secondary)
            Text(amount.budgetCurrencyString(code: config.ledgerCurrencyCode)).fontWeight(.semibold)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}
