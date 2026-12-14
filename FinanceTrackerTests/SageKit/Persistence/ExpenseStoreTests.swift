import Foundation
import SwiftData
import Testing
import UIKit
@testable import SageKit

@Suite("Expense store")
struct ExpenseStoreTests {
    private enum SaveFailure: Error {
        case expected
    }

    @Test @MainActor
    func monthlyTagBudgetsAndRankingsCountRefundsAndHiddenTagsOnce() throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        let dining = ExpenseTag.dining
        let travel = ExpenseTag(name: "Travel", uiColor: .systemPurple, emoji: "")
        travel.isHiddenFromExpenseEntry = true
        let syncedCopy = ExpenseTag(id: travel.id, name: travel.name, uiColor: travel.uiColor, emoji: "")
        let month = try #require(Calendar.current.dateInterval(of: .month, for: .now))
        store.addExpense(Expense(name: "Dinner", amount: 20, date: month.start, tags: [dining, travel, syncedCopy]))
        store.addExpense(Expense(name: "Refund", amount: -4, date: month.start, tags: [dining]))
        store.addExpense(Expense(name: "Cash", amount: 8, date: month.start))
        store.addExpense(Expense(name: "Later", amount: 100, date: month.end, tags: [travel]))
        try store.save()

        let expenses = try store.fetchExpenses(for: month.start)
        let totals = TagSpending.totals(in: expenses)
        #expect(totals[dining.id]?.amount == 16)
        #expect(totals[travel.id]?.amount == 20)
        #expect(totals[nil] == nil)
        let ranked = TagSpending.ranked(in: expenses, includeUntagged: true)
        #expect(ranked.map(\.id) == [travel.id, dining.id, nil])
        #expect(ranked.map(\.amount) == [20, 16, 8])

        let dinner = try #require(expenses.first { $0.name == "Dinner" })
        dinner.tags = [travel]
        #expect(TagSpending.totals(in: expenses)[dining.id]?.amount == -4)
        #expect(TagSpending.totals(in: expenses)[travel.id]?.amount == 20)
    }

    @Test @MainActor
    func testAndPreviewContainersRemainLocal() throws {
        for purpose in [SageModelContainer.Purpose.test, .preview, .previewEmpty] {
            let container = try SageModelContainer.make(for: purpose)
            #expect(container.configurations.first?.cloudKitContainerIdentifier == nil)
            #expect(container.configurations.first?.isStoredInMemoryOnly == true)
        }
    }

    @Test @MainActor
    func freshWidgetContextReadsChangesSavedByAnotherContainer() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appendingPathComponent("Sage.sqlite")
        let schema = Schema(versionedSchema: SageSchemaV10.self)

        func openContainer() throws -> ModelContainer {
            try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(
                    schema: schema, url: storeURL, cloudKitDatabase: .none
                )]
            )
        }

        let widgetContainer = try openContainer()
        let appContainer = try openContainer()
        let initialContext = ModelContext(widgetContainer)
        #expect(try initialContext.fetch(FetchDescriptor<Expense>()).isEmpty)

        let appContext = ModelContext(appContainer)
        appContext.insert(Expense(name: "Imported", amount: 12))
        try appContext.save()

        let freshContext = ModelContext(widgetContainer)
        let widgetStore = ExpenseStore(context: freshContext, preferences: .standard)
        #expect(try widgetStore.fetchExpenses().map(\.name) == ["Imported"])
    }

    @Test @MainActor
    func staleShortcutTagDoesNotSilentlyClearTheExistingSelection() throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        let tag = ExpenseTag.dining
        let expense = Expense(name: "Lunch", amount: 14, tags: [tag])
        store.addExpense(expense)
        try store.save()

        let missing = UUID()
        #expect(throws: ExpenseStore.WriteError.missingTag(missing)) {
            try store.updateExpenseAndSave(id: expense.id) { model, context in
                model.tags = try ExpenseStore.tags(withIDs: [missing], in: context)
            }
        }
        let saved = try #require(ModelContext(container).fetch(FetchDescriptor<Expense>()).first)
        #expect(saved.tags?.map(\.id) == [tag.id])
    }

    @Test @MainActor
    func isolatedWriteDoesNotSavePendingAppEdits() throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        store.context.autosaveEnabled = false
        let existing = Expense(name: "Original", amount: 18, category: .needs)
        store.addExpense(existing)
        try store.save()
        existing.name = "Pending edit"

        let entity = try store.addExpenseAndSave(
            Expense(name: "Shortcut", amount: 4, category: .wants),
            tagIDs: []
        )

        let verificationContext = ModelContext(container)
        let persisted = try verificationContext.fetch(FetchDescriptor<Expense>())
        #expect(Set(persisted.map(\.name)) == ["Original", "Shortcut"])
        #expect(persisted.contains { $0.id == entity.id })
        #expect(existing.name == "Pending edit")
        #expect(store.context.hasChanges)
    }

    @Test @MainActor
    func failedIsolatedWriteRollsBackWithoutDiscardingPendingAppEdits() throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        store.context.autosaveEnabled = false
        let tag = ExpenseTag(name: "Dining", uiColor: .systemBlue, emoji: "")
        let existing = Expense(name: "Original", amount: 18, category: .needs, tags: [tag])
        store.context.insert(tag)
        store.addExpense(existing)
        try store.save()
        existing.name = "Pending edit"
        var failedContext: ModelContext?

        do {
            _ = try store.addExpenseAndSave(
                Expense(name: "Failed shortcut", amount: 4, category: .wants),
                tagIDs: [tag.id]
            ) { context in
                failedContext = context
                #expect(context.hasChanges)
                throw SaveFailure.expected
            }
            Issue.record("The save failure was suppressed.")
        } catch SaveFailure.expected {
            let context = try #require(failedContext)
            #expect(!context.hasChanges)
            // A later save must not resurrect the failed insertion or its tag relationship.
            try context.save()
            let verificationContext = ModelContext(container)
            let persisted = try verificationContext.fetch(FetchDescriptor<Expense>())
            #expect(persisted.map(\.name) == ["Original"])
            #expect(persisted.first?.tags?.map(\.id) == [tag.id])
            let persistedTag = try #require(verificationContext.fetch(FetchDescriptor<ExpenseTag>()).first)
            #expect(persistedTag.taggedExpenses?.map(\.id) == [existing.id])
            #expect(existing.name == "Pending edit")
            #expect(store.context.hasChanges)
            #expect(tag.taggedExpenses?.map(\.id) == [existing.id])
        }
    }

    @Test @MainActor
    func monthlyFetchAndSnapshotUseHalfOpenMonthInterval() throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        let calendar = Calendar.current
        let month = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 15)))
        let interval = try #require(calendar.dateInterval(of: .month, for: month))
        let beforeMonth = Expense(name: "Before month", amount: 100, category: .needs, date: interval.start.addingTimeInterval(-1))
        let atStart = Expense(name: "Month start", amount: 10, category: .needs, date: interval.start)
        let middle = Expense(name: "Midmonth", amount: 20, category: .wants, date: month)
        let beforeEnd = Expense(name: "Month end", amount: 30, category: .savings, date: interval.end.addingTimeInterval(-1))
        let atEnd = Expense(name: "Next month start", amount: 200, category: .wants, date: interval.end)
        for expense in [middle, atEnd, beforeMonth, atStart, beforeEnd] {
            store.addExpense(expense)
        }
        try store.save()

        let expenses = try store.fetchExpenses(for: month)
        #expect(expenses.map(\.id) == [beforeEnd.id, middle.id, atStart.id])
        #expect(try store.fetchExpenses(for: interval.end).map(\.id) == [atEnd.id])

        let snapshot = try store.monthlySnapshot(for: month)
        #expect(snapshot.spent.total == 60)
        #expect(snapshot.spent[.needs] == 10)
        #expect(snapshot.spent[.wants] == 20)
        #expect(snapshot.spent[.savings] == 30)
        #expect(snapshot.recentExpenses.map(\.id) == [beforeEnd.id, middle.id, atStart.id])
    }

    @Test @MainActor
    func recentExpensesSelectNewestAcrossMonthsBeforeApplyingLimit() throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        let calendar = Calendar.current
        let month = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 15)))
        let boundary = try #require(calendar.dateInterval(of: .month, for: month)).end
        let oldest = Expense(name: "Oldest", amount: 1, date: month)
        let previousMonth = Expense(name: "Previous month", amount: 2, date: boundary.addingTimeInterval(-1))
        let atBoundary = Expense(name: "Month start", amount: 3, date: boundary)
        let newest = Expense(name: "Newest", amount: 4, date: boundary.addingTimeInterval(1))
        for expense in [previousMonth, newest, oldest, atBoundary] {
            store.addExpense(expense)
        }
        try store.save()

        let expenses = try store.fetchRecentExpenses(limit: 3)
        #expect(expenses.map(\.id) == [newest.id, atBoundary.id, previousMonth.id])
    }

    @Test @MainActor
    func deleteRemovesSavedExpense() throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        let expense = Expense(name: "Delete Me", amount: 18, category: .needs)

        store.addExpense(expense)
        try store.save()
        #expect(try store.fetchExpenses().map(\.name) == ["Delete Me"])

        store.deleteExpense(expense)
        try store.save()

        #expect(try store.fetchExpenses().isEmpty)
    }

    @Test @MainActor
    func unavailableStoreThrowsInsteadOfUsingEmptyData() throws {
        let store = try ExpenseStore.unavailable()

        #expect(throws: ExpenseStore.StoreError.unavailable) { try store.fetchExpenses() }
        #expect(throws: ExpenseStore.StoreError.unavailable) { try store.monthlySnapshot() }
        #expect(throws: ExpenseStore.StoreError.unavailable) {
            try store.addExpenseAndSave(Expense(name: "Coffee", amount: 4), tagIDs: [])
        }
    }
}

extension ExpenseStoreTests {
    @Test @MainActor
    func updateMarksTheExpenseAsUserEditedButAddDoesNot() throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        let added = try store.addExpenseAndSave(Expense(name: "Coffee", amount: 4, category: .wants), tagIDs: [])
        let fetchAdded = { try ModelContext(container).fetch(FetchDescriptor<Expense>()).first }
        #expect(try fetchAdded()?.userEditedAt == nil)

        let before = Date.now
        _ = try store.updateExpenseAndSave(id: added.id) { expense, _ in expense.amount = 5 }

        let updated = try #require(try fetchAdded())
        #expect(updated.amount == 5)
        #expect(try #require(updated.userEditedAt) >= before)
    }
}
