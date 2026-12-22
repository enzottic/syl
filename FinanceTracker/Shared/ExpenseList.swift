import SwiftUI
import SwiftData
import SageKit

struct ExpenseList: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppRouter.self) private var appRouter

    let expenses: [Expense]
    var groupedByDay = false
    var rowStyle: ExpenseRowItem.Style = .standard
    var onRowHeightChange: ((PersistentIdentifier, CGFloat) -> Void)? = nil

    private struct Deletion {
        let expense: Expense
        let rule: RecurringExpenseRule?
    }

    @State private var deletion: Deletion?
    @State private var deleteErrorMessage: String?
    /// Hides a row while SwiftData removes it from the parent query. Its
    /// persistent identifier is safe to read after model detachment.
    @State private var deletingExpenseIDs: Set<PersistentIdentifier> = []

    var body: some View {
        let visible = expenses.filter { !deletingExpenseIDs.contains($0.persistentModelID) }
        Group {
            if groupedByDay {
                let days = Dictionary(grouping: visible) { Calendar.current.startOfDay(for: $0.date) }
                ForEach(days.sorted { $0.key > $1.key }, id: \.key) { day in
                    Section {
                        rows(day.value)
                    } header: {
                        Text(day.key.formatted(date: .abbreviated, time: .omitted)).font(.caption)
                    }
                }
            } else {
                rows(visible)
            }
        }
        .alert("Delete Expense?", isPresented: $deletion.isPresent(), presenting: deletion) { item in
            Button(item.rule == nil ? "Delete" : "Delete Expense Only", role: .destructive) {
                deleteExpense(item.expense)
            }
            .accessibilityIdentifier("confirm-delete-expense-button")
            if let rule = item.rule {
                Button("Delete Expense and Rule", role: .destructive) {
                    deleteExpense(item.expense, recurringRule: rule)
                }
                .accessibilityIdentifier("confirm-delete-expense-and-rule-button")
            }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            if item.rule != nil {
                Text("This expense is recurring. Delete its recurring rule to stop future expenses. Previous expenses will not be deleted.")
            }
        }
        .errorAlert("Could not delete expense", message: $deleteErrorMessage)
    }

    private func rows(_ items: [Expense]) -> some View {
        ForEach(items) { expense in
            editLink(for: expense) {
                let row = ExpenseRowItem(expense: expense, style: rowStyle)
                if let onRowHeightChange {
                    row.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        onRowHeightChange(expense.persistentModelID, height)
                    }
                } else {
                    row
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("expense-row-\(expense.name)")
            .swipeActions {
                Button("Delete") { confirmDeletion(of: expense) }
                    .tint(.red)
                    .accessibilityIdentifier("delete-expense-action")
                Button("Duplicate") { appRouter.addExpense(copying: expense) }
                    .accessibilityIdentifier("duplicate-expense-action")
            }
            .contextMenu {
                Button("Duplicate", systemImage: "plus.square.on.square") { appRouter.addExpense(copying: expense) }
                Button("Delete", systemImage: "trash", role: .destructive) { confirmDeletion(of: expense) }
            }
        }
    }

    @ViewBuilder
    private func editLink<Label: View>(for expense: Expense, @ViewBuilder label: () -> Label) -> some View {
        if appRouter.isWide {
            Button {
                appRouter.editSheet = expense
            } label: {
                HStack {
                    label()
                    if rowStyle == .standard {
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(.rect)
            }
        } else {
            NavigationLink(value: AppRoute.expenseDetail(expense), label: label)
        }
    }

    private func confirmDeletion(of expense: Expense) {
        do {
            let rule = try RecurringExpenseService(modelContext: modelContext).rule(for: expense)
            deletion = Deletion(expense: expense, rule: rule)
        } catch {
            deleteErrorMessage = error.localizedDescription
        }
    }

    private func deleteExpense(_ expense: Expense, recurringRule: RecurringExpenseRule? = nil) {
        let expenseID = expense.persistentModelID

        deletion = nil
        withAnimation {
            _ = deletingExpenseIDs.insert(expenseID)
        }
        modelContext.delete(expense)
        if let recurringRule {
            modelContext.delete(recurringRule)
        }

        do {
            try modelContext.save()
            appRouter.showToast(SageToast(
                message: recurringRule == nil ? "Expense deleted" : "Expense and recurring rule deleted",
                kind: .success
            ))
        } catch {
            modelContext.rollback()
            withAnimation {
                _ = deletingExpenseIDs.remove(expenseID)
            }
            deleteErrorMessage = error.localizedDescription
        }
    }
}

#Preview {
    @Previewable @State var fixture = {
        let container = try! SageModelContainer.make(for: .previewEmpty)
        let expenses = [
            Expense(name: "Car Insurance", amount: 123.43, category: .needs, tag: .billsAndUtils),
            Expense(name: "Coffee", amount: 6.50, tag: .dining),
        ]
        expenses.forEach { container.mainContext.insert($0) }
        try! container.mainContext.save()
        return (container: container, expenses: expenses)
    }()

    NavigationStack {
        List {
            ExpenseList(expenses: fixture.expenses)
        }
    }
    .environmentInjection(container: fixture.container)
}
