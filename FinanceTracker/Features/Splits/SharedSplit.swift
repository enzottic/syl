import Foundation
import SageKit

struct SharedSplit {
    let split: ExpenseSplit
    let link: URL

    init(_ draft: SplitDraft) throws {
        split = try draft.split()
        link = try split.link()
    }
}

extension ExpenseStore {
    /// Saves a new expense at the payer's share. Creates the link first, so a split that can't be sent saves nothing.
    func save(_ draft: ExpenseEntryDraft, splitting split: SplitDraft) throws -> (expense: ExpenseEntryDraft, shared: SharedSplit) {
        let shared = try SharedSplit(split)
        var expense = draft
        expense.amount = shared.split.payerShare.doubleValue
        expense.note = shared.split.note(addedTo: draft.note)
        try save(expense, currencyCode: split.currencyCode)
        return (expense, shared)
    }

    /// Creates the link before saving, so a split that can't be sent never changes the expense.
    func saveSplit(_ draft: SplitDraft, ofExpenseWithID id: UUID) throws -> SharedSplit {
        let shared = try SharedSplit(draft)
        guard let expense = try fetchExpenses(with: [id]).first else { throw WriteError.expenseNotFound }
        try saveSplit(
            ofExpenseWithID: id, originalAmount: draft.amount, share: shared.split.payerShare.doubleValue,
            note: shared.split.note(addedTo: expense.note), currencyCode: draft.currencyCode
        )
        // Without a fetch, the open screen's copy of the expense keeps the old amount a moment longer.
        _ = try? fetchExpenses(with: [id])
        return shared
    }
}
