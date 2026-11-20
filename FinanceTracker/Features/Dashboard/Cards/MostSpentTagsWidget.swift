//
//  MostSpentTagsWidget.swift
//  FinanceTracker
//
//  Created by Enzo on 8/17/26.
//
import SwiftUI
import SwiftData
import SageKit

struct MostSpentTagsWidget: View {
    @Environment(AppConfiguration.self) private var config
    @Query private var monthlyExpenses: [Expense]

    private let maximumRows = 3

    private struct Row: Identifiable {
        let tag: ExpenseTag
        var amount: Double
        var id: UUID { tag.id }
    }

    private var rows: [Row] {
        var totals: [UUID: Row] = [:]
        for expense in monthlyExpenses {
            for tag in expense.tags ?? [] where !tag.isDeleted {
                totals[tag.id, default: Row(tag: tag, amount: 0)].amount += expense.amount
            }
        }
        return totals.values
            .sorted { $0.amount > $1.amount }
            .prefix(maximumRows)
            .map { $0 }
    }

    init(selectedMonth: Date) {
        _monthlyExpenses = expenseQuery(for: selectedMonth)
    }

    var body: some View {
        let rows = rows
        let largest = rows.first?.amount ?? 0
        VStack(spacing: 0) {
            ForEach(rows) { row in
                rowView(row, progress: largest > 0 ? row.amount / largest : 0)
                if row.id != rows.last?.id {
                    Divider()
                }
            }
        }
    }

    private func rowView(_ row: Row, progress: Double) -> some View {
        let amount = row.amount.currencyString(code: config.ledgerCurrencyCode)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                TagGlyphView(tag: row.tag)
                    .frame(width: 22)
                Text(row.tag.name)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(amount)
                    .fontWeight(.semibold)
                    .monospacedDigit()
            }
            .font(.subheadline)

            DashboardProgressBar(progress: progress, tint: .sage, height: 5)
                .padding(.leading, 32)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.tag.name)
        .accessibilityValue(amount)
    }
}

#Preview {
    MostSpentTagsWidget(selectedMonth: .now)
        .dashboardCard(verticalPadding: 4)
        .padding()
        .environmentInjection()
}
