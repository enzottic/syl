import SwiftUI
import SwiftData
import SageKit

struct ExpenseRowItem: View {
    enum Style {
        case standard, dashboard
    }

    @Environment(\.relativeDateReference) private var referenceDate
    @Environment(\.categoryColors) private var categoryColors
    @Environment(AppConfiguration.self) private var config
    let expense: Expense
    var style: Style = .standard

    private var tags: [ExpenseTag] { expense.tags ?? [] }

    private var accessibilityDescription: String {
        var parts = [
            expense.name,
            expense.amount.currencyString(code: config.ledgerCurrencyCode),
            expense.category.rawValue,
            expense.date.relative(to: referenceDate)
        ]
        let tagNames = tags.filter { !$0.isDeleted }.map(\.name)
        if !tagNames.isEmpty {
            parts.append("Tags: \(tagNames.joined(separator: ", "))")
        }
        if expense.recurringExpenseId != nil {
            parts.append("Recurring expense")
        }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        // A deleted expense's row can re-render during its removal animation,
        // after saving has detached the model and cleared its attributes.
        if expense.modelContext != nil && !expense.isDeleted {
            row
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilityDescription)
        }
    }

    @ViewBuilder
    private var row: some View {
        switch style {
        case .dashboard:
            DashboardExpenseRow(
                name: expense.name, amount: expense.amount, category: expense.category,
                tags: tags, timing: .recorded(expense.date, recurring: expense.recurringExpenseId != nil)
            )
        case .standard:
            ExpenseRowView(
                name: expense.name,
                amount: expense.amount.currencyString(code: config.ledgerCurrencyCode),
                date: expense.date.relative(to: referenceDate),
                categoryName: expense.category.rawValue,
                categoryColor: expense.category.color(in: categoryColors),
                glyph: tags.first?.glyph,
                tagColor: config.expenseColorSource == .tag ? tags.first?.color : nil,
                extraTagCount: max(tags.count - 1, 0),
                isRecurring: expense.recurringExpenseId != nil
            )
        }
    }
}

#Preview {
    // A row stays empty unless its expense belongs to a context.
    @Previewable @State var fixture = {
        let container = try! SageModelContainer.make(for: .previewEmpty)
        let expenses = [Expense.example, .recurringExample]
        expenses.forEach(container.mainContext.insert)
        return (container: container, expenses: expenses)
    }()

    List(fixture.expenses) { ExpenseRowItem(expense: $0) }
        .environmentInjection(container: fixture.container)
}
