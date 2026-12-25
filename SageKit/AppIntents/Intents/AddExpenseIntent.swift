import Foundation
import AppIntents
import SwiftData
import SwiftUI
import WidgetKit

public struct AddExpenseAppIntent: AppIntent {
    public static var title: LocalizedStringResource = "Add New Expense"
    public static var description = IntentDescription(
        "Adds one expense or refund to Syl using a name and amount from the request, a receipt, or a booking confirmation. Syl infers a missing category from past expenses or asks for it."
    )
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(
        title: "Name",
        description: "A short description of the purchase, such as \"Flight to LA\", \"Groceries\", or \"Netflix\"."
    )
    var name: String

    @Parameter(
        title: "Amount",
        description: "The total paid, including taxes and fees, in Syl's ledger currency. Syl doesn't convert currencies. Use a negative amount for a refund.",
        requestValueDialog: "What's the amount?"
    )
    var amount: IntentCurrencyAmount

    @Parameter(
        title: "Category",
        description: "Needs are essentials like rent, bills, and groceries. Wants are non-essentials like dining out and entertainment. Savings is money set aside. Leave empty to let Syl choose from earlier expenses.",
        requestValueDialog: "Which category: Needs, Wants, or Savings?"
    )
    var category: ExpenseCategory?

    @Parameter(title: "Date", description: "When the money was spent. Defaults to now.")
    var date: Date?

    @Parameter(title: "Tags", description: "The person's own tags to file the expense under, if any.")
    var tags: [ExpenseTagEntity]?

    @Parameter(title: "Note", description: "Optional extra detail to keep with the expense.")
    var note: String?

    @Dependency
    var expenseStore: ExpenseStore

    // Tests supply their in-memory ledger's currency without touching shared preferences.
    var currencyCodeProvider: @Sendable () throws -> String = { try LedgerCurrency.requireCode() }
    var smartTaggingModeProvider: @Sendable () -> SmartTaggingMode = {
        SmartTaggingMode.stored(in: SagePreferences.defaults) ?? .history
    }

    public static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$name) for \(\.$amount)") {
            \.$category
            \.$date
            \.$tags
            \.$note
        }
    }

    public init() { }

    @MainActor
    public init(donating draft: ExpenseEntryDraft, amount: Double, currencyCode: String) {
        self.init()
        self.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        // Decimal(Double) would turn 4.1 into 4.0999….
        let decimal = Decimal(string: String(amount), locale: Locale(identifier: "en_US_POSIX")) ?? Decimal(amount)
        self.amount = IntentCurrencyAmount(amount: decimal, currencyCode: currencyCode)
        self.category = draft.category
        self.date = draft.date
        self.tags = draft.tags.isEmpty ? nil : draft.tags.map(\.entity)
        let trimmedNote = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
        self.note = trimmedNote.isEmpty ? nil : trimmedNote
    }

    @MainActor
    public func perform() async throws -> some ReturnsValue<ExpenseEntity> & ProvidesDialog & ShowsSnippetView {
        try expenseStore.requireAvailable()
        let currencyCode = try currencyCodeProvider()
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw $name.needsValueError("Enter an expense name.")
        }
        // Siri can hand over a blank amount instead of asking, so treat it as missing rather than invalid.
        guard !amount.amount.isNaN, amount.amount != 0 else {
            throw $amount.needsValueError("What's the amount?")
        }
        guard let expenseAmount = MonetaryAmount.ledgerValue(amount.amount, currencyCode: currencyCode) else {
            throw $amount.needsValueError("\(MonetaryAmount.validationMessage)")
        }
        var tagIDs = (tags ?? []).map(\.id)
        var wasTagSuggested = false
        if tagIDs.isEmpty {
            let context = expenseStore.context
            let allTags = try context.fetch(FetchDescriptor<ExpenseTag>())
            if let suggestion = await TagSuggestionService().suggestTag(
                forExpenseNamed: trimmedName, tags: allTags, in: context, mode: smartTaggingModeProvider()
            ) {
                tagIDs = [suggestion.tag.id]
                wasTagSuggested = true
            }
        }
        guard let resolvedCategory = try category
                ?? expenseStore.inferredCategory(forName: trimmedName, tagID: tagIDs.first) else {
            throw $category.needsValueError("Which category: Needs, Wants, or Savings?")
        }

        let expense = Expense(
            name: trimmedName,
            amount: expenseAmount,
            category: resolvedCategory,
            date: date ?? .now,
            note: note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        )
        let entity = try expenseStore.addExpenseAndSave(expense, tagIDs: tagIDs)
        WidgetCenter.shared.reloadAllTimelines()
        let formattedAmount = expenseAmount.currencyString(code: currencyCode)
        let suggestedTagNote = wasTagSuggested ? entity.tags.first.map { ", tagged \($0.name)" } ?? "" : ""
        return .result(
            value: entity,
            dialog: "Added \(trimmedName) for \(formattedAmount) to \(resolvedCategory.rawValue)\(suggestedTagNote).",
            view: ExpenseCardView(expense: entity)
        )
    }
}

// Gate only the ToolIntent conformance. @AppIntent(.tool) would require iOS 27.3 for the whole shortcut.
#if canImport(AppIntents, _version: 301.2)
@available(iOS 27.3, macOS 27.3, *)
extension AddExpenseAppIntent: ToolIntent { }
#endif
