import Foundation
import SwiftData

extension ExpenseStore {
    /// A recurring entry and its first occurrence are one transaction.
    @discardableResult
    public func save(
        _ draft: ExpenseEntryDraft,
        currencyCode: String,
        save: (ModelContext) throws -> Void = { try $0.save() }
    ) throws -> UUID {
        let amount = try draft.validate(currencyCode: currencyCode)
        // Accepting a keyboard suggestion adds a trailing space.
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return try isolatedWrite(save: save) { context in
            let tags = try Self.tags(withIDs: draft.tags.map(\.id), in: context)
            let expense: Expense
            if draft.isRecurring {
                let rule = RecurringExpenseRule(
                    name: name, amount: amount, note: draft.note, category: draft.category, tags: tags,
                    frequency: draft.recurrenceFrequency, startDate: draft.date, lastGeneratedDate: draft.date
                )
                context.insert(rule)
                expense = rule.expense(on: draft.date)
            } else {
                expense = Expense(name: name, amount: amount, category: draft.category,
                                  date: draft.date, tags: tags, note: draft.note)
            }
            context.insert(expense)
            return expense.id
        }
    }

    /// The recurring rule, when included, takes every resulting value so future expenses match this one.
    public func saveEdits(
        _ draft: ExpenseEntryDraft,
        to expense: Expense,
        updatingRule: Bool,
        currencyCode: String,
        save: (ModelContext) throws -> Void = { try $0.save() }
    ) throws {
        let amount = try draft.validate(currencyCode: currencyCode, preserving: expense.amount)
        let modelID = expense.persistentModelID
        try isolatedWrite(save: save) { context in
            guard let expense = try context.fetch(FetchDescriptor<Expense>(
                predicate: #Predicate { $0.persistentModelID == modelID }
            )).first else { throw WriteError.expenseNotFound }
            try draft.applyEdits(to: expense, amount: amount, in: context)
            expense.markUserEdited()
            guard updatingRule else { return }

            guard let ruleID = expense.recurringExpenseId, let rule = try context.fetch(FetchDescriptor<RecurringExpenseRule>(
                predicate: #Predicate { $0.id == ruleID }
            )).first else { throw WriteError.recurringRuleNotFound }
            guard expense.amount == rule.amount
                    || MonetaryAmount.isValid(expense.amount, currencyCode: currencyCode, requiresPositive: true) else {
                throw ExpenseEntryDraft.ValidationError.invalidAmount
            }
            rule.name = expense.name
            rule.amount = expense.amount
            rule.category = expense.category
            rule.tags = expense.tags
            rule.note = expense.note
        }
    }
}
