import AppIntents
import Foundation
import Testing
@testable import SageKit

@Suite("Add expense shortcut", .sharedExpenseStore)
struct AddExpenseIntentTests {
    @Test(arguments: ExpenseCategory.allCases) @MainActor
    func savesTrimmedNameAmountAndSelectedCategoryAndDate(category: ExpenseCategory) async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        let intent = makeAddIntent(store, name: "  Groceries  ", amount: 24.50)
        intent.category = category
        intent.date = Date(timeIntervalSince1970: 1_700_000_000)

        _ = try await intent.perform()

        let expense = try #require(store.fetchExpenses().first)
        #expect(expense.name == "Groceries")
        #expect(expense.amount == 24.50)
        #expect(expense.category == category)
        #expect(expense.date == intent.date)
    }

    @Test @MainActor
    func rejectsInvalidValuesWithoutSaving() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        for (name, amount) in [
            ("  ", Decimal(5)), ("Coffee", .zero),
            ("Coffee", Decimal(string: "0.004")!), ("Coffee", Decimal(string: "-0.004")!),
            ("Coffee", Decimal(1_000_000_001)), ("Coffee", .greatestFiniteMagnitude), ("Coffee", .nan)
        ] {
            let intent = makeAddIntent(store, name: name, amount: amount)
            intent.category = .wants
            await #expect(throws: (any Error).self) { try await intent.perform() }
        }
        #expect(try store.fetchExpenses().isEmpty)
    }

    @Test(arguments: [("USD", -12.34), ("JPY", -123.0), ("KWD", -12.345)]) @MainActor
    func savesRefundWithoutChangingAmount(currencyCode: String, amount: Double) async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        let intent = makeAddIntent(store, name: "Refund", amount: Decimal(string: String(amount))!, currencyCode: currencyCode)
        intent.category = .wants

        _ = try await intent.perform()

        let expense = try #require(store.fetchExpenses().first)
        #expect(expense.amount == amount)
    }

    @Test(arguments: [
        ("USD", "USD", "12.345"), ("JPY", "JPY", "12.34"), ("KWD", "KWD", "12.3456"),
        ("JPY", "USD", "25.50"), ("USD", "USD", "25.000000000000000001")
    ]) @MainActor
    func rejectsExcessLedgerPrecisionBeforeConvertingToDouble(ledger: String, spoken: String, amount: String) async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        var intent = makeAddIntent(store, amount: try #require(Decimal(string: amount)), currencyCode: spoken)
        intent.currencyCodeProvider = { ledger }
        intent.category = .wants

        await #expect(throws: (any Error).self) { try await intent.perform() }
        #expect(try store.fetchExpenses().isEmpty)
    }

    @Test @MainActor
    func requiresConfirmedCurrencyBeforeWriting() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        var intent = makeAddIntent(store)
        intent.category = .wants
        intent.currencyCodeProvider = { throw LedgerCurrency.Error.notEstablished }

        await #expect(throws: LedgerCurrency.Error.notEstablished) { try await intent.perform() }
        #expect(try store.fetchExpenses().isEmpty)
    }

    @Test(arguments: ["EUR", ""]) @MainActor
    func usesLedgerCurrencyWithoutConvertingAmount(inputCurrency: String) async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        var intent = makeAddIntent(store, amount: 25, currencyCode: inputCurrency)
        intent.category = .wants
        intent.currencyCodeProvider = { "USD" }

        _ = try await intent.perform()

        let expense = try #require(store.fetchExpenses().first)
        #expect(expense.amount == 25)
    }
}
