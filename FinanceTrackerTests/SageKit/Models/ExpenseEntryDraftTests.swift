import Foundation
import SwiftData
import Testing
@testable import SageKit

@Suite("Expense entry draft")
@MainActor
struct ExpenseEntryDraftTests {
    @Test
    func removingASuggestedTagDeclinesItForThatName() {
        var draft = ExpenseEntryDraft()
        draft.name = "Gas"
        #expect(draft.acceptsTagSuggestion)
        draft.applySuggestedTag(.billsAndUtils)
        draft.tags = []
        #expect(!draft.acceptsTagSuggestion)

        draft.name = "Dinner"
        #expect(draft.acceptsTagSuggestion)
        draft.applySuggestedTag(.dining)
        draft.name = "Lunch"
        #expect(draft.tags.isEmpty)
        #expect(draft.acceptsTagSuggestion)
    }

    @Test
    func renamingRemovesOnlyAnUntouchedSuggestedTag() {
        let dining = ExpenseTag.dining
        let bills = ExpenseTag.billsAndUtils
        var draft = ExpenseEntryDraft()
        draft.name = "Gas"
        draft.applySuggestedTag(bills)
        draft.name = "Dinner"
        #expect(draft.tags.isEmpty)

        draft.applySuggestedTag(dining)
        draft.tags.append(bills)
        draft.name = "Dinner downtown"
        #expect(draft.tags.count == 2)

        draft.tags = [dining]
        draft.name = "Lunch"
        #expect(draft.tags.map(\.id) == [dining.id])
    }

    @Test
    func newDraftUsesOneStableDateAndTracksRevertedEdits() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        var draft = ExpenseEntryDraft(now: date)
        #expect(draft.name.isEmpty)
        #expect(draft.amount == nil)
        #expect(draft.category == .needs)
        #expect(draft.date == date)
        #expect(draft.tags.isEmpty)
        #expect(draft.note.isEmpty)
        #expect(!draft.isRecurring)
        #expect(draft.recurrenceFrequency == .monthly)
        #expect(!draft.hasChanges)

        draft.note = "Remember this"
        #expect(draft.hasChanges)
        draft.note = ""
        #expect(!draft.hasChanges)
        draft.date = date.addingTimeInterval(1)
        #expect(draft.hasChanges)
        draft.date = date
        draft.recurrenceFrequency = .weekly
        #expect(draft.hasChanges)
        draft.recurrenceFrequency = .monthly
        #expect(!draft.hasChanges)
    }

    @Test
    func duplicationCopiesOldFormFieldsAndUsesThemAsBaseline() {
        let tag = ExpenseTag.dining
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let source = Expense(
            name: "Lunch", amount: 12.34, category: .wants, date: date,
            tags: [tag], note: "  Shared\nmeal  ", recurringExpenseId: UUID()
        )
        var draft = ExpenseEntryDraft(expense: source, now: date.addingTimeInterval(100))
        #expect(draft.name == source.name)
        #expect(draft.amount == source.amount)
        #expect(draft.category == source.category)
        #expect(draft.date == source.date)
        #expect(draft.tags.map(\.id) == [tag.id])
        #expect(draft.note == source.note)
        #expect(!draft.isRecurring)
        #expect(draft.recurrenceFrequency == .monthly)
        #expect(!draft.hasChanges)

        draft.name = "Dinner"
        #expect(draft.hasChanges)
        #expect(source.name == "Lunch")
        draft.name = source.name
        #expect(!draft.hasChanges)
        draft.amount = 20
        #expect(draft.hasChanges)
        draft.amount = source.amount
        draft.category = .savings
        #expect(draft.hasChanges)
        draft.category = source.category
        draft.isRecurring = true
        #expect(draft.hasChanges)
        draft.isRecurring = false
        #expect(!draft.hasChanges)
    }

    @Test
    func tagBaselineUsesSelectionIdentityNotOrderOrMutableMetadata() {
        let first = ExpenseTag.dining
        let second = ExpenseTag.shopping
        var draft = ExpenseEntryDraft(expense: Expense(name: "Meal", amount: 5, tags: [first, second]))
        first.name = "Renamed"
        draft.tags = [second, first, first]
        #expect(!draft.hasChanges)
        draft.tags = [second]
        #expect(draft.hasChanges)
        draft.tags = [first, second]
        #expect(!draft.hasChanges)
    }

    @Test
    func deletedTagsLeaveAnOpenDraftWithoutCountingAsAnEdit() throws {
        let container = try SageModelContainer.make(for: .test)
        let context = container.mainContext
        let dining = ExpenseTag.dining
        let bills = ExpenseTag.billsAndUtils
        let expense = Expense(name: "Dinner", amount: 20, tags: [dining])
        context.insert(expense)
        context.insert(bills)
        try context.save()
        var draft = ExpenseEntryDraft(expense: expense)

        context.delete(dining)
        try context.save()
        draft.dropDeletedTags(keeping: [bills])
        #expect(draft.tags.isEmpty)
        #expect(!draft.hasChanges)

        draft.tags.append(bills)
        #expect(draft.hasChanges)
        try ExpenseStore(modelContainer: container).saveEdits(draft, to: expense, updatingRule: false, currencyCode: "USD")
        let saved = try #require(ModelContext(container).fetch(FetchDescriptor<Expense>()).first)
        #expect(saved.tags?.map(\.id) == [bills.id])
    }

    @Test
    func ruleEditsPreserveTheOriginalAmountButValidateChangesInTheCurrentCurrency() throws {
        let rule = RecurringExpenseRule(name: "Rent", amount: 12.34, note: "", category: .needs,
                                        frequency: .weekly, startDate: .now)
        var draft = ExpenseEntryDraft(rule: rule)
        #expect(!draft.hasChanges)
        draft.note = "New note"
        #expect(draft.hasChanges)
        #expect(try draft.validate(currencyCode: "JPY", preserving: rule.amount) == 12.34)
        draft.amount = -12
        #expect(throws: ExpenseEntryDraft.ValidationError.invalidAmount) {
            try draft.validate(currencyCode: "JPY", preserving: rule.amount)
        }
        #expect(rule.note.isEmpty)
    }

    @Test
    func validationUsesLedgerMinorUnitsAndDoesNotNormalizeTextOrAmount() throws {
        var draft = ExpenseEntryDraft()
        draft.name = "  Refund  "
        draft.note = "  Original\nreceipt  "
        draft.amount = -12.34
        #expect(try draft.validate(currencyCode: "USD") == -12.34)
        #expect(draft.name == "  Refund  ")
        #expect(draft.note == "  Original\nreceipt  ")
        #expect(throws: ExpenseEntryDraft.ValidationError.invalidAmount) {
            try draft.validate(currencyCode: "JPY")
        }
        draft.amount = 1.234
        #expect(try draft.validate(currencyCode: "KWD") == 1.234)
        draft.amount = 0.1 + 0.2
        #expect(try draft.validate(currencyCode: "USD") == 0.1 + 0.2)
    }
}
