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
        return try isolatedWrite(save: save) { context in
            let tags = try Self.tags(withIDs: draft.tags.map(\.id), in: context)
            let expense: Expense
            if draft.isRecurring {
                let rule = RecurringExpenseRule(
                    name: draft.name, amount: amount, note: draft.note, category: draft.category, tags: tags,
                    frequency: draft.recurrenceFrequency, startDate: draft.date, lastGeneratedDate: draft.date
                )
                context.insert(rule)
                expense = rule.expense(on: draft.date)
            } else {
                expense = Expense(name: draft.name, amount: amount, category: draft.category,
                                  date: draft.date, tags: tags, note: draft.note)
            }
            context.insert(expense)
            return expense.id
        }
    }
}
