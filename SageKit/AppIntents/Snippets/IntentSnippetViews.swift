// Siri speaks a result's dialog but doesn't draw returned entities, so results supply these views.

import SwiftUI

struct ExpenseListSnippetView: View {
    static let visibleRowLimit = 6

    let expenses: [ExpenseEntity]
    /// Includes matches beyond those in `expenses`.
    let matchCount: Int
    let total: Double
    let colors: CategoryColors

    init(expenses: [ExpenseEntity], matchCount: Int, total: Double, colors: CategoryColors = .load()) {
        self.expenses = expenses
        self.matchCount = matchCount
        self.total = total
        self.colors = colors
    }

    var hiddenCount: Int { matchCount - min(expenses.count, Self.visibleRowLimit) }

    var body: some View {
        if matchCount > 0 {
            list
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 10) {
            SnippetHeader(
                title: matchCount == 1 ? "1 expense" : "\(matchCount) expenses",
                amount: total
            )
            ForEach(expenses.prefix(Self.visibleRowLimit), id: \.id) { expense in
                Divider()
                ExpenseRowView(expense, colors: colors)
            }
            if hiddenCount > 0 {
                Text("and \(hiddenCount) more")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .snippetCard()
    }
}

struct UpcomingExpensesSnippetView: View {
    let upcoming: [UpcomingRecurringExpense]
    let days: Int
    let colors: CategoryColors

    init(upcoming: [UpcomingRecurringExpense], days: Int, colors: CategoryColors = .load()) {
        self.upcoming = upcoming
        self.days = days
        self.colors = colors
    }

    var body: some View {
        if !upcoming.isEmpty {
            list
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 10) {
            SnippetHeader(
                title: days == 1 ? "Due in the next day" : "Due in the next \(days) days",
                amount: upcoming.reduce(0) { $0 + $1.amount }
            )
            ForEach(Array(upcoming.prefix(ExpenseListSnippetView.visibleRowLimit).enumerated()), id: \.offset) { _, item in
                Divider()
                ExpenseRowView(
                    name: item.name,
                    amount: item.amount.currencyString,
                    date: item.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()),
                    categoryName: item.category.rawValue,
                    categoryColor: colors.color(for: item.category),
                    glyph: nil,
                    isRecurring: true
                )
            }
            let hidden = upcoming.count - ExpenseListSnippetView.visibleRowLimit
            if hidden > 0 {
                Text("and \(hidden) more")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .snippetCard()
    }
}

struct AmountSummarySnippetView: View {
    let title: String
    let amount: Double
    let detail: String?
    /// Above 1 means over budget, or past a savings target.
    let progress: Double?
    let goal: BudgetStatus.Goal
    let tint: Color

    init(title: String, amount: Double, detail: String? = nil, progress: Double? = nil,
         goal: BudgetStatus.Goal = .limit, tint: Color = .accentColor) {
        self.title = title
        self.amount = amount
        self.detail = detail
        self.progress = progress
        self.goal = goal
        self.tint = tint
    }

    var isOverBudget: Bool { goal == .limit && (progress ?? 0) > 1 }

    var progressLabel: String? {
        progress.map { "\(Int(($0 * 100).rounded())) percent of \(goal == .target ? "savings target reached" : "budget used")" }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(amount.currencyString)
                .font(.largeTitle.weight(.semibold))
                .monospacedDigit()
            if let progress {
                ProgressView(value: min(max(progress, 0), 1))
                    .tint(isOverBudget ? .red : tint)
                    .accessibilityLabel(progressLabel ?? "")
            }
            if let detail {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .snippetCard()
    }
}

extension View {
    // Siri can render light-mode content against a dark background.
    func snippetCard() -> some View {
        padding()
            .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: 20, style: .continuous))
    }
}

private struct SnippetHeader: View {
    let title: String
    let amount: Double

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.headline)
            Spacer()
            Text(amount.currencyString)
                .font(.headline)
                .monospacedDigit()
        }
    }
}

#Preview("List") {
    let tag = ExpenseTag(name: "Coffee", uiColor: .brown, emoji: "☕")
    let expenses = [
        Expense(name: "Latte", amount: 5.25, category: .wants, tags: [tag]),
        Expense(name: "Beans", amount: 18, category: .needs),
    ].map(\.entity)
    return ExpenseListSnippetView(expenses: expenses, matchCount: 9, total: 64.5)
}

#Preview("Summary") {
    AmountSummarySnippetView(title: "Left in your Wants budget", amount: 212.4,
                             detail: "$387.60 of $600.00 spent this month", progress: 0.646)
}
