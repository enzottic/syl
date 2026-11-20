//
//  SingleCategoryUtilizationWidget.swift
//  FinanceTracker
//
//  Created by Enzo on 7/12/26.
//
import SwiftUI
import SwiftData
import SageKit

struct SingleCategoryUtilizationWidget: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(AppRouter.self) private var appRouter
    @Environment(\.categoryColors) private var categoryColors

    let category: ExpenseCategory
    private let selectedMonth: Date

    @Query var monthlyExpenses: [Expense]

    init(category: ExpenseCategory, selectedMonth: Date) {
        self.category = category
        self.selectedMonth = selectedMonth
        _monthlyExpenses = expenseQuery(for: selectedMonth)
    }

    private var spent: Double {
        switch category {
        case .wants: monthlyExpenses.wantsUsed
        case .needs: monthlyExpenses.needsUsed
        case .savings: monthlyExpenses.savingsUsed
        @unknown default: 0
        }
    }

    private var budget: Double {
        switch category {
        case .wants: config.wantsBudget
        case .needs: config.needsBudget
        case .savings: config.savingsBudget
        @unknown default: 0
        }
    }

    private var utilization: Double {
        budget == 0 ? 0 : spent / budget
    }

    private var status: BudgetStatus { BudgetStatus(spent: spent, budget: budget, goal: category.budgetGoal) }
    private var isOverBudget: Bool { status.isOverBudget }
    private var tint: Color { isOverBudget ? .red : category.color(in: categoryColors) }

    var body: some View {
        Button {
            appRouter.push(.categoryDetail(category, selectedMonth))
        } label: {
            content
                .padding(.vertical, 14)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var content: some View {
        let code = config.ledgerCurrencyCode
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(category.rawValue)
                        .font(.headline)
                    Text("\(Text(spent.currencyString(code: code)).foregroundStyle(isOverBudget ? .red : .primary)) of \(budget.currencyStringRounded(code: code))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 3) {
                    Text(utilization.formatted(.percent.precision(.fractionLength(0))))
                        .font(.headline)
                        .foregroundStyle(isOverBudget ? .red : .primary)
                    statusText
                        .font(.caption)
                        .foregroundStyle(isOverBudget ? .red : .secondary)
                }

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            DashboardProgressBar(progress: utilization, tint: tint)
        }
    }

    private var statusText: Text {
        let code = config.ledgerCurrencyCode
        return switch status {
        case .noBudget: Text("No budget set")
        case .noTarget: Text("No savings target")
        case .underBudget(let remaining): Text("\(remaining.currencyString(code: code)) left")
        case .overBudget(let amount): Text("\(amount.currencyString(code: code)) over")
        case .belowTarget(let remaining): Text("\(remaining.currencyString(code: code)) to target")
        case .targetReached: Text("Target reached")
        }
    }
}

#Preview {
    SingleCategoryUtilizationWidget(category: .wants, selectedMonth: .now)
        .padding()
        .environmentInjection()
}
