import Foundation
import SwiftData
import Testing
import UIKit
@testable import SageKit

@Suite("Expense entry transactions")
@MainActor
struct ExpenseEntryStoreTests {
    private enum SaveFailure: Error { case expected }

    @Test(arguments: [12.34, -12.34])
    func savesBasicExpenseOrRefundWithTrimmedNameAndNoRecurrence(amount: Double) throws {
        let container = try SageModelContainer.make(for: .test)
        var draft = validDraft()
        draft.amount = amount
        let id = try ExpenseStore(modelContainer: container).save(draft, currencyCode: "USD")

        let reader = ModelContext(container)
        let expenses = try reader.fetch(FetchDescriptor<Expense>())
        let expense = try #require(expenses.first)
        #expect(expenses.count == 1)
        #expect(expense.id == id)
        #expect(expense.name == "Lunch")
        #expect(expense.amount == amount)
        #expect(expense.category == draft.category)
        #expect(expense.date == draft.date)
        #expect(expense.note == draft.note)
        #expect(expense.tags?.isEmpty == true)
        #expect(expense.recurringExpenseId == nil)
        #expect(expense.recurringOccurrenceKey == nil)
        #expect(expense.recurringScheduledDate == nil)
        #expect(try reader.fetchCount(FetchDescriptor<RecurringExpenseRule>()) == 0)
    }

    @Test
    func resolvesTagsByIDAndDoesNotCommitPendingAppEdits() throws {
        let container = try SageModelContainer.make(for: .test)
        let appContext = container.mainContext
        appContext.autosaveEnabled = false
        let tag = ExpenseTag.dining
        let secondTag = ExpenseTag.shopping
        let existing = Expense(name: "Original", amount: 8, tags: [tag])
        appContext.insert(existing)
        appContext.insert(secondTag)
        try appContext.save()
        existing.name = "Pending expense edit"
        tag.name = "Pending tag edit"
        var draft = validDraft()
        draft.tags = [tag, secondTag, tag]

        let id = try ExpenseStore(modelContainer: container).save(draft, currencyCode: "USD")

        let reader = ModelContext(container)
        let expenses = try reader.fetch(FetchDescriptor<Expense>())
        let saved = try #require(expenses.first { $0.id == id })
        #expect(Set((saved.tags ?? []).map(\.id)) == [tag.id, secondTag.id])
        #expect(saved.tags?.count == 2)
        #expect(expenses.first { $0.id == existing.id }?.name == "Original")
        let savedTag = try #require(reader.fetch(FetchDescriptor<ExpenseTag>()).first { $0.id == tag.id })
        #expect(savedTag.name == "Dining")
        #expect(Set((savedTag.taggedExpenses ?? []).map(\.id)) == [existing.id, id])
        #expect(try reader.fetchCount(FetchDescriptor<ExpenseTag>()) == 2)
        #expect(existing.name == "Pending expense edit")
        #expect(tag.name == "Pending tag edit")
        #expect(appContext.hasChanges)
    }

    @Test(arguments: RecurrenceFrequency.allCases.map(\.rawValue))
    func recurrenceSavesRuleAndFirstOccurrenceTogether(frequencyName: String) throws {
        let frequency = try #require(RecurrenceFrequency(rawValue: frequencyName))
        let container = try SageModelContainer.make(for: .test)
        let tag = ExpenseTag.subscriptions
        container.mainContext.insert(tag)
        try container.mainContext.save()
        var draft = validDraft()
        draft.tags = [tag]
        draft.isRecurring = true
        draft.recurrenceFrequency = frequency
        var commits = 0

        let id = try ExpenseStore(modelContainer: container).save(draft, currencyCode: "USD") { context in
            commits += 1
            #expect(context !== container.mainContext)
            #expect(!context.autosaveEnabled)
            #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 1)
            #expect(try context.fetchCount(FetchDescriptor<RecurringExpenseRule>()) == 1)
            try context.save()
        }

        let reader = ModelContext(container)
        let expense = try #require(reader.fetch(FetchDescriptor<Expense>()).first)
        let rule = try #require(reader.fetch(FetchDescriptor<RecurringExpenseRule>()).first)
        #expect(commits == 1)
        #expect(expense.id == id)
        #expect(rule.name == "Lunch")
        #expect(rule.amount == draft.amount)
        #expect(rule.note == draft.note)
        #expect(rule.category == draft.category)
        #expect(rule.tags?.map(\.id) == [tag.id])
        #expect(expense.tags?.map(\.id) == [tag.id])
        #expect(rule.frequency == frequency)
        #expect(rule.startDate == draft.date)
        #expect(rule.lastGeneratedDate == draft.date)
        #expect(rule.recurrenceTimeZoneIdentifier == TimeZone.current.identifier)
        #expect(rule.recurrenceEffectiveDate == nil)
        #expect(rule.endDate == nil)
        #expect(expense.recurringExpenseId == rule.id)
        let key = RecurringExpenseOccurrence.key(ruleID: rule.id, scheduledDate: draft.date)
        #expect(expense.recurringOccurrenceKey == key)
        #expect(expense.recurringScheduledDate == RecurringExpenseOccurrence.scheduledDate(forKey: key, ruleID: rule.id))

        expense.date = draft.date.addingTimeInterval(86_400)
        try reader.save()
        let verification = ModelContext(container)
        let moved = try #require(verification.fetch(FetchDescriptor<Expense>()).first)
        #expect(moved.recurringOccurrenceKey == key)
        #expect(moved.recurringScheduledDate == RecurringExpenseOccurrence.scheduledDate(forKey: key, ruleID: rule.id))
        // The saved cursor and occurrence identity keep maintenance from duplicating the first entry.
        try RecurringExpenseService(modelContext: verification).generateAllExpenses(through: draft.date)
        #expect(try verification.fetchCount(FetchDescriptor<Expense>()) == 1)
    }

    @Test
    func duplicationCreatesFreshExpenseWithoutSourceRecurrenceOrAccount() throws {
        let container = try SageModelContainer.make(for: .test)
        let account = ExpenseAccount(id: UUID(), name: "Bank", type: .bankAccount)
        let source = Expense(
            name: "Subscription", amount: 20, note: "Original note",
            recurringExpenseId: UUID(), account: account
        )
        container.mainContext.insert(source)
        try container.mainContext.save()
        let draft = ExpenseEntryDraft(expense: source)
        let id = try ExpenseStore(modelContainer: container).save(draft, currencyCode: "USD")
        let reader = ModelContext(container)
        let expenses = try reader.fetch(FetchDescriptor<Expense>())
        let duplicate = try #require(expenses.first { $0.id == id })
        #expect(expenses.count == 2)
        #expect(id != source.id)
        #expect(duplicate.note == source.note)
        #expect(duplicate.recurringExpenseId == nil)
        #expect(duplicate.recurringOccurrenceKey == nil)
        #expect(duplicate.recurringScheduledDate == nil)
        #expect(duplicate.account == nil)
        #expect(try reader.fetchCount(FetchDescriptor<RecurringExpenseRule>()) == 0)
    }

    @Test(arguments: [false, true])
    func savingAnEditKeepsChangesMadeElsewhereWhileTheFormWasOpen(updatingRule: Bool) throws {
        let container = try SageModelContainer.make(for: .test)
        let rule = RecurringExpenseRule(name: "Coffee", amount: 4, note: "", category: .wants, frequency: .monthly, startDate: .now)
        let expense = rule.expense(on: .now)
        container.mainContext.insert(rule)
        container.mainContext.insert(expense)
        try container.mainContext.save()
        let store = ExpenseStore(modelContainer: container)
        var draft = ExpenseEntryDraft(expense: expense)

        let tag = ExpenseTag.dining
        container.mainContext.insert(tag)
        try container.mainContext.save()
        _ = try store.updateExpenseAndSave(id: expense.id) { expense, context in
            expense.amount = 14
            expense.tags = try ExpenseStore.tags(withIDs: [tag.id], in: context)
        }
        draft.name = "Espresso "
        draft.note = "With Sam"
        try store.saveEdits(draft, to: expense, updatingRule: updatingRule, currencyCode: "USD")

        let reader = ModelContext(container)
        let saved = try #require(reader.fetch(FetchDescriptor<Expense>()).first)
        #expect(saved.name == "Espresso" && saved.note == "With Sam")
        #expect(saved.amount == 14 && saved.tags?.map(\.id) == [tag.id])
        let savedRule = try #require(reader.fetch(FetchDescriptor<RecurringExpenseRule>()).first)
        #expect(savedRule.name == (updatingRule ? "Espresso" : "Coffee"))
        #expect(savedRule.amount == (updatingRule ? 14 : 4))
        #expect(savedRule.tags?.map(\.id) ?? [] == (updatingRule ? [tag.id] : []))
    }

    @Test
    func updatingARuleRejectsARefundWithoutSavingTheExpense() throws {
        let container = try SageModelContainer.make(for: .test)
        let rule = RecurringExpenseRule(name: "Coffee", amount: 4, note: "", category: .wants, frequency: .monthly, startDate: .now)
        let expense = rule.expense(on: .now)
        container.mainContext.insert(rule)
        container.mainContext.insert(expense)
        try container.mainContext.save()
        let store = ExpenseStore(modelContainer: container)
        var draft = ExpenseEntryDraft(expense: expense)
        draft.amount = -4
        #expect(throws: ExpenseEntryDraft.ValidationError.invalidAmount) {
            try store.saveEdits(draft, to: expense, updatingRule: true, currencyCode: "USD")
        }
        #expect(try ModelContext(container).fetch(FetchDescriptor<Expense>()).first?.amount == 4)
        try store.saveEdits(draft, to: expense, updatingRule: false, currencyCode: "USD")
        #expect(try ModelContext(container).fetch(FetchDescriptor<Expense>()).first?.amount == -4)
    }

    @Test
    func validationFailuresNeverReachCommitOrWriteModels() throws {
        let container = try SageModelContainer.make(for: .test)
        let saver = ExpenseStore(modelContainer: container)
        var cases: [(ExpenseEntryDraft, String, ExpenseEntryDraft.ValidationError)] = []
        var draft = validDraft()
        draft.name = " \n\t "
        cases.append((draft, "USD", .missingName))
        for amount: Double? in [nil, 0, .nan, .infinity, -.infinity, 1.001, 1_000_000_001] {
            draft = validDraft()
            draft.amount = amount
            cases.append((draft, "USD", .invalidAmount))
        }
        draft = validDraft()
        draft.isRecurring = true
        draft.amount = -5
        cases.append((draft, "USD", .invalidAmount))
        draft = validDraft()
        cases.append((draft, "invalid", .invalidAmount))
        draft.date = Date(timeIntervalSince1970: .infinity)
        cases.append((draft, "USD", .invalidDate))
        draft.isRecurring = true
        draft.date = Date(timeIntervalSince1970: 1e20)
        cases.append((draft, "USD", .invalidDate))

        for (invalid, currency, expected) in cases {
            #expect(throws: expected) {
                try saver.save(invalid, currencyCode: currency) { _ in
                    Issue.record("Validation must fail before commit")
                }
            }
        }
        let reader = ModelContext(container)
        #expect(try reader.fetchCount(FetchDescriptor<Expense>()) == 0)
        #expect(try reader.fetchCount(FetchDescriptor<RecurringExpenseRule>()) == 0)
        #expect(try reader.fetchCount(FetchDescriptor<ExpenseTag>()) == 0)
        #expect(!container.mainContext.hasChanges)
    }

    @Test(arguments: [false, true])
    func unavailableOrAmbiguousTagFailsWithoutWrites(ambiguous: Bool) throws {
        let container = try SageModelContainer.make(for: .test)
        let tag = ExpenseTag.dining
        if ambiguous {
            container.mainContext.insert(tag)
            container.mainContext.insert(ExpenseTag(id: tag.id, name: "Copy", uiColor: .systemBlue, emoji: ""))
            try container.mainContext.save()
        }
        var draft = validDraft()
        draft.isRecurring = true
        draft.tags = [tag]
        let expected: ExpenseStore.WriteError = ambiguous ? .ambiguousTag(tag.id) : .missingTag(tag.id)
        #expect(throws: expected) {
            try ExpenseStore(modelContainer: container).save(draft, currencyCode: "USD")
        }
        let reader = ModelContext(container)
        #expect(try reader.fetchCount(FetchDescriptor<Expense>()) == 0)
        #expect(try reader.fetchCount(FetchDescriptor<RecurringExpenseRule>()) == 0)
        #expect(try reader.fetchCount(FetchDescriptor<ExpenseTag>()) == (ambiguous ? 2 : 0))
    }

    @Test
    func failedCommitRollsBackRuleExpenseAndTagLinksAndAllowsRetry() throws {
        let container = try SageModelContainer.make(for: .test)
        let appContext = container.mainContext
        appContext.autosaveEnabled = false
        let tag = ExpenseTag.dining
        let existing = Expense(name: "Original", amount: 8, tags: [tag])
        appContext.insert(existing)
        try appContext.save()
        existing.name = "Pending edit"
        var draft = validDraft()
        draft.tags = [tag]
        draft.isRecurring = true
        let saver = ExpenseStore(modelContainer: container)
        var failedContext: ModelContext?

        #expect(throws: SaveFailure.expected) {
            try saver.save(draft, currencyCode: "USD") { context in
                failedContext = context
                #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 2)
                #expect(try context.fetchCount(FetchDescriptor<RecurringExpenseRule>()) == 1)
                throw SaveFailure.expected
            }
        }
        let failed = try #require(failedContext)
        #expect(!failed.hasChanges)
        try failed.save()
        let reader = ModelContext(container)
        #expect(try reader.fetch(FetchDescriptor<Expense>()).map(\.name) == ["Original"])
        #expect(try reader.fetchCount(FetchDescriptor<RecurringExpenseRule>()) == 0)
        let persistedTag = try #require(reader.fetch(FetchDescriptor<ExpenseTag>()).first)
        #expect(persistedTag.taggedExpenses?.map(\.id) == [existing.id])
        #expect((persistedTag.taggedRecurringRules ?? []).isEmpty)
        #expect(existing.name == "Pending edit")
        #expect(appContext.hasChanges)

        try saver.save(draft, currencyCode: "USD")
        let retryReader = ModelContext(container)
        #expect(try retryReader.fetchCount(FetchDescriptor<Expense>()) == 2)
        #expect(try retryReader.fetchCount(FetchDescriptor<RecurringExpenseRule>()) == 1)
    }

    @Test(arguments: [false, true])
    func savingWithAnExistingIDReportsItAndSavesNothing(isRecurring: Bool) throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        let shareID = UUID()
        var draft = validDraft()
        draft.isRecurring = isRecurring
        #expect(try store.save(draft, id: shareID, currencyCode: "USD") == shareID)

        draft.name = "Second tap"
        #expect(throws: ExpenseStore.WriteError.expenseAlreadyAdded) {
            try store.save(draft, id: shareID, currencyCode: "USD") { _ in
                Issue.record("A duplicate must fail before commit")
            }
        }

        let reader = ModelContext(container)
        let expenses = try reader.fetch(FetchDescriptor<Expense>())
        #expect(expenses.map(\.id) == [shareID])
        #expect(expenses.first?.name == "Lunch")
        let rules = try reader.fetch(FetchDescriptor<RecurringExpenseRule>())
        #expect(rules.count == (isRecurring ? 1 : 0))
        #expect(expenses.first?.recurringExpenseId == rules.first?.id)
    }

    @Test
    func failedSaveWithAnIDCanBeRetriedWithTheSameID() throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        let shareID = UUID()
        #expect(throws: SaveFailure.expected) {
            try store.save(validDraft(), id: shareID, currencyCode: "USD") { _ in throw SaveFailure.expected }
        }
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<Expense>()) == 0)
        try store.save(validDraft(), id: shareID, currencyCode: "USD")
        #expect(try ModelContext(container).fetch(FetchDescriptor<Expense>()).map(\.id) == [shareID])
    }

    @Test
    func splittingChangesOnlyTheAmountAndNote() throws {
        let container = try SageModelContainer.make(for: .test)
        let tag = ExpenseTag.dining
        let account = ExpenseAccount(id: UUID(), name: "Card", type: .creditCard)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let expense = Expense(name: "Taco night", amount: 90, category: .needs, date: date,
                              tags: [tag], note: "Patio", account: account)
        let other = Expense(name: "Groceries", amount: 90, note: "Weekly")
        container.mainContext.insert(expense)
        container.mainContext.insert(other)
        try container.mainContext.save()

        try ExpenseStore(modelContainer: container).saveSplit(
            ofExpenseWithID: expense.id, originalAmount: 90, share: 30, note: "Patio\nSplit $90.00", currencyCode: "USD"
        )

        let expenses = try ModelContext(container).fetch(FetchDescriptor<Expense>())
        let saved = try #require(expenses.first { $0.id == expense.id })
        #expect(expenses.count == 2)
        #expect(saved.amount == 30 && saved.note == "Patio\nSplit $90.00")
        #expect(saved.userEditedAt != nil)
        #expect(saved.name == "Taco night" && saved.category == .needs && saved.date == date)
        #expect(saved.tags?.map(\.id) == [tag.id] && saved.account?.id == account.id)
        let untouched = try #require(expenses.first { $0.id == other.id })
        #expect(untouched.amount == 90 && untouched.note == "Weekly" && untouched.userEditedAt == nil)
    }

    @Test
    func splittingARecurringOccurrenceSurvivesRepairAndGeneration() throws {
        let container = try SageModelContainer.make(for: .test)
        let context = container.mainContext
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let rule = RecurringExpenseRule(name: "Internet", amount: 90, note: "Fiber", category: .needs, frequency: .monthly, startDate: date)
        let expense = rule.expense(on: date)
        context.insert(rule)
        context.insert(expense)
        try context.save()
        let key = try #require(expense.recurringOccurrenceKey)

        try ExpenseStore(modelContainer: container).saveSplit(
            ofExpenseWithID: expense.id, originalAmount: 90, share: 45, note: "Split $90.00", currencyCode: "USD"
        )
        // Another device generated the same occurrence, and repair keeps the lower ID.
        let copy = rule.expense(on: date)
        copy.id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        context.insert(copy)
        try context.save()
        let maintenance = try RecurringExpenseService(modelContext: ModelContext(container)).generateAllExpenses(through: date)

        #expect(maintenance.generatedCount == 0 && maintenance.repair.removedCount == 1)
        let reader = ModelContext(container)
        let expenses = try reader.fetch(FetchDescriptor<Expense>())
        let saved = try #require(expenses.first)
        #expect(expenses.count == 1)
        #expect(saved.amount == 45 && saved.note == "Split $90.00")
        #expect(saved.recurringExpenseId == rule.id && saved.recurringOccurrenceKey == key)
        #expect(saved.recurringScheduledDate == RecurringExpenseOccurrence.scheduledDate(forKey: key, ruleID: rule.id))
        let savedRule = try #require(reader.fetch(FetchDescriptor<RecurringExpenseRule>()).first)
        #expect(savedRule.amount == 90 && savedRule.note == "Fiber")
    }

    @Test
    func splittingRefusesADeletedOrChangedExpenseAndInvalidShares() throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        let expense = Expense(name: "Taco night", amount: 90, note: "Patio")
        container.mainContext.insert(expense)
        try container.mainContext.save()
        let id = expense.id
        func split(from original: Double, to share: Double) throws {
            try store.saveSplit(ofExpenseWithID: id, originalAmount: original, share: share, note: "Split", currencyCode: "USD")
        }

        for share in [0, -30, 90, 120, 30.001, .nan] {
            #expect(throws: ExpenseEntryDraft.ValidationError.invalidAmount) { try split(from: 90, to: share) }
        }
        _ = try store.updateExpenseAndSave(id: id) { expense, _ in expense.amount = 60 }
        #expect(throws: ExpenseStore.WriteError.expenseAmountChanged) { try split(from: 90, to: 30) }
        let saved = try #require(ModelContext(container).fetch(FetchDescriptor<Expense>()).first)
        #expect(saved.amount == 60 && saved.note == "Patio")

        try store.deleteExpenseAndSave(id: id)
        #expect(throws: ExpenseStore.WriteError.expenseNotFound) { try split(from: 60, to: 30) }
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<Expense>()) == 0)
    }

    @Test
    func failedSplitLeavesTheExpenseUnchanged() throws {
        let container = try SageModelContainer.make(for: .test)
        let expense = Expense(name: "Taco night", amount: 90, note: "Patio")
        container.mainContext.insert(expense)
        try container.mainContext.save()

        #expect(throws: SaveFailure.expected) {
            try ExpenseStore(modelContainer: container).saveSplit(
                ofExpenseWithID: expense.id, originalAmount: 90, share: 30, note: "Split", currencyCode: "USD"
            ) { _ in throw SaveFailure.expected }
        }

        let saved = try #require(ModelContext(container).fetch(FetchDescriptor<Expense>()).first)
        #expect(saved.amount == 90 && saved.note == "Patio" && saved.userEditedAt == nil)
    }

    private func validDraft() -> ExpenseEntryDraft {
        var draft = ExpenseEntryDraft(now: Date(timeIntervalSince1970: 1_800_000_000.1234))
        draft.name = "  Lunch  "
        draft.amount = 12.34
        draft.category = .wants
        draft.note = "  Receipt\nSecond line  "
        return draft
    }
}
