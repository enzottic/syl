import AppIntents
import Foundation
import SwiftData
import Testing
import UIKit
@testable import SageKit

@Suite("Expense batch operations", .sharedExpenseStore)
struct ExpenseBatchTests {
    @Test
    func resultDialogAgreesInNumber() {
        func dialog(skipped count: Int) -> String {
            BatchAddExpensesIntent.summaryDialog(for: ExpenseBatchResult(
                dryRun: false, currencyCode: "USD", added: [],
                skipped: (0..<count).map { _ in .init(id: UUID(), name: "Coffee") }, createdTags: []
            ))
        }
        #expect(dialog(skipped: 1) == "That expense was already in Syl. Nothing new was added.")
        #expect(dialog(skipped: 2) == "All 2 expenses were already in Syl. Nothing new was added.")
    }

    @Test @MainActor
    func addsMultipleExpensesAtomicallyWithTagsAndRefunds() async throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        let groceries = ExpenseTag(name: "Groceries", uiColor: .green, emoji: "🛒")
        let coffee = ExpenseTag(name: "Coffee", uiColor: .brown, emoji: "☕")
        store.context.insert(groceries)
        store.context.insert(coffee)
        try store.save()

        let id1 = UUID()
        let id2 = UUID()
        let id3 = UUID()
        let date = try #require(ExpenseBatchValidation.parseDate("2026-06-15"))

        let result = try await store.addExpensesAndSave(
            [
                ExpenseBatchItem(
                    id: id1,
                    name: "Trader Joe's",
                    amount: Decimal(string: "54.25")!,
                    category: .needs,
                    date: date,
                    tagNames: ["groceries"],
                    note: "Weekly run"
                ),
                ExpenseBatchItem(
                    id: id2,
                    name: "Blue Bottle",
                    amount: Decimal(string: "6.50")!,
                    category: .wants,
                    date: date,
                    tagIDs: [coffee.id]
                ),
                ExpenseBatchItem(
                    id: id3,
                    name: "Shoe return",
                    amount: Decimal(string: "-42.00")!,
                    category: .wants,
                    date: date
                )
            ],
            currencyCode: "USD",
            options: ExpenseBatchOptions(expectedCurrencyCode: "usd", useSmartTagging: false)
        )

        #expect(!result.dryRun)
        #expect(result.currencyCode == "USD")
        #expect(result.added.count == 3)
        #expect(result.skipped.isEmpty)
        #expect(result.totalAddedAmount == 18.75)

        let stored = try store.fetchExpenses()
        #expect(stored.count == 3)
        #expect(Set(stored.map(\.id)) == [id1, id2, id3])
        let tj = try #require(stored.first { $0.id == id1 })
        #expect(tj.amount == 54.25)
        #expect(tj.tags?.map(\.id) == [groceries.id])
        #expect(tj.note == "Weekly run")
    }

    @Test @MainActor
    func rejectsEntireBatchWhenAnyItemIsInvalid() async throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)

        do {
            _ = try await store.addExpensesAndSave(
                [
                    ExpenseBatchItem(name: "Valid Lunch", amount: 12, category: .wants),
                    ExpenseBatchItem(name: "Bad Decimals", amount: Decimal(string: "12.345")!, category: .wants),
                    ExpenseBatchItem(name: "Unknown Tag", amount: 5, category: .wants, tagNames: ["Nonexistent"])
                ],
                currencyCode: "USD",
                options: ExpenseBatchOptions(createMissingTags: false, useSmartTagging: false)
            )
            Issue.record("Invalid batch was accepted")
        } catch ExpenseBatchError.validationFailed(let issues) {
            #expect(issues.map(\.index) == [1, 2])
        }

        #expect(try store.fetchExpenses().isEmpty)
    }

    @Test @MainActor
    func skipsExistingUUIDsOnRetryAndRejectsDuplicateIDsInSameBatch() async throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        let id1 = UUID()
        let id2 = UUID()

        let first = try await store.addExpensesAndSave(
            [ExpenseBatchItem(id: id1, name: "Coffee", amount: 5, category: .wants)],
            currencyCode: "USD",
            options: ExpenseBatchOptions(useSmartTagging: false)
        )
        #expect(first.added.count == 1)

        let retry = try await store.addExpensesAndSave(
            [
                ExpenseBatchItem(id: id1, name: "Coffee", amount: 5, category: .wants),
                ExpenseBatchItem(id: id2, name: "Lunch", amount: 15, category: .needs)
            ],
            currencyCode: "USD",
            options: ExpenseBatchOptions(useSmartTagging: false)
        )
        #expect(retry.added.map(\.expense.id) == [id2])
        #expect(retry.skipped.map(\.id) == [id1])
        #expect(try store.fetchExpenses().count == 2)

        let dupID = UUID()
        await #expect(throws: ExpenseBatchError.self) {
            try await store.addExpensesAndSave(
                [
                    ExpenseBatchItem(id: dupID, name: "A", amount: 1, category: .wants),
                    ExpenseBatchItem(id: dupID, name: "B", amount: 2, category: .wants)
                ],
                currencyCode: "USD",
                options: ExpenseBatchOptions(useSmartTagging: false)
            )
        }
        #expect(try store.fetchExpenses().count == 2)
    }

    @Test @MainActor
    func rejectsCurrencyMismatchBeforeSaving() async throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)

        await #expect(throws: ExpenseBatchError.currencyMismatch(expected: "USD", actual: "EUR")) {
            try await store.addExpensesAndSave(
                [ExpenseBatchItem(name: "Croissant", amount: 4, category: .wants)],
                currencyCode: "USD",
                options: ExpenseBatchOptions(expectedCurrencyCode: "EUR", useSmartTagging: false)
            )
        }
        #expect(try store.fetchExpenses().isEmpty)
    }

    @Test @MainActor
    func createsMissingTagsOnceWhenOptedInAndSupportsDryRun() async throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)

        let items = [
            ExpenseBatchItem(name: "Bus", amount: 3, category: .needs, tagNames: ["Transit"]),
            ExpenseBatchItem(name: "Subway", amount: 3, category: .needs, tagNames: ["transit"])
        ]
        let preview = try await store.addExpensesAndSave(
            items, currencyCode: "USD",
            options: ExpenseBatchOptions(createMissingTags: true, useSmartTagging: false, dryRun: true)
        )
        #expect(preview.dryRun)
        #expect(preview.added.count == 2)
        #expect(preview.createdTags == ["Transit"])
        #expect(try store.fetchExpenses().isEmpty)
        #expect(try store.fetchAllTags().isEmpty)

        let committed = try await store.addExpensesAndSave(
            items, currencyCode: "USD",
            options: ExpenseBatchOptions(createMissingTags: true, useSmartTagging: false, dryRun: false)
        )
        #expect(committed.added.count == 2)
        #expect(committed.createdTags == ["Transit"])
        #expect(try store.fetchAllTags().count == 1)
        #expect(try store.fetchExpenses().count == 2)
    }

    @Test(arguments: [
        ("2026-12-24T10:00:00Z", 0), ("2026-12-24T10:00Z", 0), ("2026-12-24T10:00:00.000Z", 0),
        ("2026-12-24T10:00-07:00", 7), ("2026-12-24T10:00:00", 7), ("2026-12-24T10:00", 7), ("2026-12-24T10:00:00.000", 7)
    ])
    func datesMayOmitSecondsAndUseLocalTimeWithoutAnOffset(raw: String, hoursBehindUTC: Double) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Denver"))
        let tenUTC = Date(timeIntervalSince1970: 1_798_106_400)
        #expect(ExpenseBatchValidation.parseDate(raw, calendar: calendar) == tenUTC + hoursBehindUTC * 3_600)
    }

    @Test(arguments: ["2026-12-24T", "2026-12-24T25:00", "2026-12-24 at noon", "2026-02-30T10:00"])
    func malformedDatesAreRejected(raw: String) {
        #expect(ExpenseBatchValidation.parseDate(raw) == nil)
    }

    @Test @MainActor
    func infersCategoryAndSmartTagFromHistoryInBatch() async throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        let coffee = ExpenseTag(name: "Coffee", uiColor: .brown, emoji: "☕")
        store.context.insert(coffee)
        store.addExpense(Expense(
            name: "Latte",
            amount: 5,
            category: .wants,
            date: .now.addingTimeInterval(-86_400),
            tags: [coffee]
        ))
        try store.save()

        let result = try await store.addExpensesAndSave(
            [ExpenseBatchItem(name: "latte", amount: Decimal(string: "5.25")!)],
            currencyCode: "USD",
            options: ExpenseBatchOptions(useSmartTagging: true, smartTaggingMode: .history)
        )

        #expect(result.added.count == 1)
        let added = try #require(result.added.first)
        #expect(added.expense.category == ExpenseCategory.wants.rawValue)
        #expect(added.expense.tags == ["Coffee"])
        #expect(added.inferredCategory)
        #expect(added.suggestedTagName == "Coffee")
    }

    @Test @MainActor
    func confirmationKeepsThePreparedIdentityDateAndInferencesButRejectsCurrencyChanges() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        let previous = Expense(name: "Cafe", amount: 3, category: .wants)
        store.addExpense(previous)
        try store.save()
        var intent = BatchAddExpensesIntent()
        intent.expenseStore = store
        intent.currencyCodeProvider = { "USD" }
        intent.expensesJSON = #"[{"name":"Cafe","amount":"4.50"}]"#
        let prepared = try await intent.prepareBatch()
        let preview = try #require(prepared.preview.added.first)
        #expect(preview.expense.category == "Wants")

        previous.category = .needs
        try store.save()
        intent.currencyCodeProvider = { "EUR" }
        #expect(throws: ExpenseBatchError.currencyMismatch(expected: "EUR", actual: "USD")) {
            try intent.commitBatch(prepared)
        }
        #expect(try store.fetchExpenses().count == 1)
        intent.currencyCodeProvider = { "USD" }
        let committed = try intent.commitBatch(prepared)
        #expect(committed.added == [preview])
    }

    @Test @MainActor
    func concurrentImportsNeverLeaveUnusedOrDuplicateTags() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        let first = ExpenseBatchItem(id: UUID(), name: "Coffee", amount: 4, category: .wants)
        let batch = try await store.prepareBatch([
            ExpenseBatchItem(id: first.id, name: first.name, amount: 4, category: .wants, tagNames: ["Unused"]),
            ExpenseBatchItem(name: "Train", amount: 3, category: .needs, tagNames: ["Transit", "transit"])
        ], currencyCode: "USD", options: .init(createMissingTags: true))
        _ = try await store.addExpensesAndSave([first], currencyCode: "USD")
        let other = ExpenseTag(name: "TRANSIT", uiColor: .blue, emoji: "")
        store.context.insert(other)
        try store.save()

        let result = try store.commit(batch)
        #expect(result.skipped.first?.id == first.id)
        #expect(result.totalAddedAmount == 3)
        #expect(result.createdTags.isEmpty)
        #expect(result.added.first?.expense.tagIDs == [other.id])
        #expect(try store.fetchAllTags().map(\.id) == [other.id])
        #expect(try store.fetchExpenses().count == 2)
    }

    @Test @MainActor
    func conflictingNewTagNamesAfterConfirmationAbortTheWholeBatch() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        let batch = try await store.prepareBatch([
            ExpenseBatchItem(name: "Bus", amount: 3, category: .needs, tagNames: ["Transit"]),
            ExpenseBatchItem(name: "Lunch", amount: 9, category: .wants, tagNames: ["Dining"])
        ], currencyCode: "USD", options: .init(createMissingTags: true))
        for name in ["Dining", " DINING "] {
            store.context.insert(ExpenseTag(name: name, uiColor: .orange, emoji: ""))
        }
        try store.save()

        #expect(throws: ExpenseBatchError.ambiguousTagName("Dining")) { try store.commit(batch) }
        #expect(try store.fetchExpenses().isEmpty)
        #expect(try store.fetchAllTags().count == 2)
    }

    @Test @MainActor
    func removedTagAbortsTheEntireConfirmedWrite() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        let tag = ExpenseTag(name: "Dining", uiColor: .orange, emoji: "")
        let id = tag.id
        store.context.insert(tag)
        try store.save()
        let batch = try await store.prepareBatch([
            ExpenseBatchItem(name: "Bus", amount: 3, category: .needs, tagNames: ["Transit"]),
            ExpenseBatchItem(name: "Lunch", amount: 9, category: .wants, tagIDs: [id])
        ], currencyCode: "USD", options: .init(createMissingTags: true))
        store.context.delete(tag)
        try store.save()
        #expect(throws: ExpenseStore.WriteError.missingTag(id)) { try store.commit(batch) }
        #expect(try store.fetchExpenses().isEmpty)
        #expect(try store.fetchAllTags().isEmpty)
    }

    @Test @MainActor
    func shortcutRejectsMalformedAndSubMinorAmountsWithoutPartialImports() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        var intent = BatchAddExpensesIntent()
        intent.expenseStore = store
        intent.currencyCodeProvider = { "USD" }
        for amount in ["\"12.50USD\"", "\"1,25\"", "\"1e\"", "true", "12.3400000000000000009"] {
            intent.expensesJSON = """
            [{"name":"Valid","amount":5,"category":"Wants"},{"name":"Bad","amount":\(amount),"category":"Needs"}]
            """
            await #expect(throws: ExpenseBatchError.self) { try await intent.prepareBatch() }
        }
        #expect(try store.fetchExpenses().isEmpty)
    }

    @Test @MainActor
    func ledgerContextReturnsCurrencyCategoriesTagsAndRecentExpenses() throws {
        let container = try SageModelContainer.make(for: .test)
        let suiteName = "ExpenseBatchTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(4000, forKey: "totalMonthlyIncome")
        defaults.set(0.5, forKey: "needsPercent")
        defaults.set(0.3, forKey: "wantsPercent")
        defaults.set(0.2, forKey: "savingsPercent")

        let store = ExpenseStore(modelContainer: container, preferences: defaults)
        let tag = ExpenseTag(name: "Dining", uiColor: .orange, emoji: "🍜")
        store.context.insert(tag)
        store.addExpense(Expense(name: "Ramen", amount: 18, category: .wants, date: .now, tags: [tag]))
        try store.save()

        let snapshot = try store.ledgerContext(currencyCode: "USD", recentLimit: 10)
        #expect(snapshot.currencyCode == "USD")
        #expect(snapshot.monthlyIncome == 4000)
        #expect(snapshot.tags.map(\.name) == ["Dining"])
        #expect(snapshot.recentExpenses.map(\.name) == ["Ramen"])
        let wants = try #require(snapshot.categories.first { $0.name == "Wants" })
        #expect(wants.monthlyBudget == 1200)
        #expect(wants.monthlySpent == 18)
        #expect(wants.monthlyRemaining == 1182)
    }

    @Test @MainActor
    func batchAddAndContextAppIntentsWorkEndToEnd() async throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)

        var batchIntent = BatchAddExpensesIntent()
        batchIntent.expenseStore = store
        batchIntent.currencyCodeProvider = { "USD" }
        batchIntent.expensesJSON = """
        [
          {"name": "Bagel", "amount": 4.5, "category": "Wants", "date": "2026-07-01"},
          {"name": "Groceries", "amount": "62.10", "category": "Needs", "date": "2026-07-02", "note": "Market"}
        ]
        """

        let batch = try await batchIntent.prepareBatch()
        let result = try batchIntent.commitBatch(batch)
        #expect(result.added.count == 2)
        #expect(result.totalAddedAmount == 66.6)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let encoded = try ShortcutJSON.encode(result)
        let roundTrip = try decoder.decode(ExpenseBatchResult.self, from: Data(encoded.utf8))
        #expect(roundTrip == result)

        var contextIntent = GetLedgerContextIntent()
        contextIntent.expenseStore = store
        contextIntent.currencyCodeProvider = { "USD" }
        contextIntent.recentLimit = 5
        let contextResult = try await contextIntent.perform()
        let json = try #require(contextResult.value)
        let decoded = try decoder.decode(LedgerContextSnapshot.self, from: Data(json.utf8))
        #expect(decoded.currencyCode == "USD")
        #expect(Set(decoded.recentExpenses.map(\.name)) == ["Bagel", "Groceries"])
    }
}
