import AppIntents
import Foundation
import SageKit

extension ExpenseEntryDraft {
    mutating func apply(_ receipt: ParsedExpense, tags allTags: [ExpenseTag]) {
        name = receipt.name
        amount = receipt.price
        if let rawDate = receipt.date {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd"
            if let parsedDate = formatter.date(from: rawDate) { date = parsedDate }
        }
        category = ExpenseCategory.allCases.first { $0.rawValue.lowercased() == receipt.category.lowercased() } ?? .needs
        if let tagName = receipt.tag,
           let tag = allTags.first(where: { $0.name == tagName && !$0.isHiddenFromExpenseEntry }) {
            tags = [tag]
        }
    }

    mutating func apply(_ suggestion: Expense) {
        name = suggestion.name
        amount = suggestion.amount
        category = suggestion.category
        tags = suggestion.tags ?? []
    }

    /// Recurring expenses aren't donated: the Add Expense intent can't describe them.
    func donateIntent(currencyCode: String) {
        guard !isRecurring, let amount else { return }
        let intent = AddExpenseAppIntent(donating: self, amount: amount, currencyCode: currencyCode)
        Task { _ = try? await IntentDonationManager.shared.donate(intent: intent) }
    }

    /// Refunds and repeating expenses can't be split.
    func canSplit(currencyCode: String) -> Bool {
        !isRecurring && MonetaryAmount.isValid(amount ?? 0, currencyCode: currencyCode, requiresPositive: true)
    }

    static func saveErrorMessage(for error: any Error) -> String {
        error is ValidationError || error is ExpenseStore.WriteError
            || error is ExpenseSplitError || error is ExpenseSplit.LinkError
            ? error.localizedDescription
            : "Syl could not save this expense. Check available storage and try again."
    }
}
