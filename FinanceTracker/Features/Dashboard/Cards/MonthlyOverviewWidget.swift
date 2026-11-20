//
//  MonthlyOverviewWidget.swift
//  FinanceTracker
//
//  Created by Enzo on 7/12/26.
//
import SwiftUI
import SwiftData
import SageKit

struct MonthlyOverviewWidget: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.categoryColors) private var categoryColors
    @Environment(\.dashboardLayoutStyle) private var style

    private let calendar = Calendar.current
    private let selectedMonth: Date
    private let categories: [ExpenseCategory] = [.needs, .wants, .savings]

    @Query var monthlyExpenses: [Expense]
    @Query var comparisonExpenses: [Expense]

    private var totalSpent: Double { monthlyExpenses.total }

    private var totalBudget: Double { Double(config.totalMonthlyIncome) }

    private var status: BudgetStatus { BudgetStatus(spent: totalSpent, budget: totalBudget) }

    private var isOverBudget: Bool { status.isOverBudget }

    init(selectedMonth: Date) {
        self.selectedMonth = selectedMonth
        let lastMonth = calendar.date(byAdding: .month, value: -1, to: selectedMonth) ?? selectedMonth
        let startOfLastMonth = calendar.dateInterval(of: .month, for: lastMonth)?.start ?? lastMonth
        let endOfSelectedMonth = calendar.dateInterval(of: .month, for: selectedMonth)?.end ?? selectedMonth

        _monthlyExpenses = expenseQuery(for: selectedMonth)
        _comparisonExpenses = expenseQuery(start: startOfLastMonth, end: endOfSelectedMonth)
    }

    var body: some View {
        let summary = SpendingMonthSummary(month: selectedMonth, expenses: comparisonExpenses)
        let change = summary.previousTotal > 0 ? (summary.total - summary.previousTotal) / summary.previousTotal : nil

        VStack(spacing: 12) {
            gauge
                .frame(maxWidth: style == .twoColumn ? 220 : 250)
                .frame(maxWidth: .infinity)

            switch style {
            case .singleColumn:
                legend
                HStack {
                    statusText
                    Spacer()
                    if let change { trendPill(change: change) }
                }
                .padding(.top, 8)
            case .twoColumn:
                statusText
                if let change { trendPill(change: change) }
            }
        }
    }

    private var segments: [ArcGaugeSegment] {
        // Overspending fills the arc, keeping each category's share visible.
        let scale = max(totalBudget, totalSpent)
        guard scale > 0 else { return [] }
        return categories.map { category in
            .init(id: category.rawValue,
                  fraction: spent(on: category) / scale,
                  color: category.color(in: categoryColors))
        }
    }

    private func spent(on category: ExpenseCategory) -> Double {
        switch category {
        case .needs: monthlyExpenses.needsUsed
        case .wants: monthlyExpenses.wantsUsed
        case .savings: monthlyExpenses.savingsUsed
        @unknown default: 0
        }
    }

    private var gauge: some View {
        SegmentedArcGauge(segments: segments) {
            VStack(spacing: 2) {
                Text("Total Spent")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(totalSpent.currencyString(code: config.ledgerCurrencyCode))
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .foregroundStyle(isOverBudget ? .red : .primary)
                if totalBudget > 0 {
                    Text("\((totalSpent / totalBudget).formatted(.percent.precision(.fractionLength(0)))) of \(totalBudget.currencyStringRounded(code: config.ledgerCurrencyCode))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private var legend: some View {
        HStack(spacing: 14) {
            ForEach(categories, id: \.self) { category in
                HStack(spacing: 5) {
                    Circle()
                        .fill(category.color(in: categoryColors))
                        .frame(width: 7, height: 7)
                    Text(category.rawValue)
                }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }

    private var statusText: some View {
        let code = config.ledgerCurrencyCode
        return Group {
            switch status {
            case .overBudget(let amount):
                Text("\(Text(amount.currencyString(code: code)).fontWeight(.semibold)) over")
                    .foregroundStyle(.red)
            case .underBudget(let remaining):
                Text("\(Text(remaining.currencyString(code: code)).fontWeight(.semibold).foregroundStyle(.primary)) remaining")
                    .foregroundStyle(.secondary)
            // The total is a spending limit, so the savings-target statuses don't occur.
            case .noBudget, .noTarget, .belowTarget, .targetReached:
                Text("No budget set")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
    }

    private func trendPill(change: Double) -> some View {
        let isSpendingMore = change > 0
        let trendColor: Color = isSpendingMore ? .red : .green
        return HStack(spacing: 4) {
            Image(systemName: isSpendingMore ? "arrow.up.right" : "arrow.down.right")
                .foregroundStyle(trendColor)
            Text("\((abs(change)).formatted(.percent.precision(.fractionLength(0)))) vs last month")
        }
        .font(.caption)
        .fontWeight(.medium)
        .foregroundStyle(.primary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(trendColor.opacity(0.12), in: .capsule)
    }
}

#Preview {
    MonthlyOverviewWidget(selectedMonth: .now)
        .dashboardCard()
        .padding()
        .environmentInjection()
}
