import Foundation
import SageKit
import SwiftData
import Testing

@Suite("Accepting a split")
@MainActor
struct SplitAcceptanceTests {
    private let container: ModelContainer
    private let store: ExpenseStore

    init() throws {
        container = try SageModelContainer.make(for: .test)
        store = ExpenseStore(modelContainer: container)
    }

    private func link(
        name: String = "Taco night", currencyCode: String = "USD", _ shares: KeyValuePairs<String, String>
    ) throws -> ExpenseSplit {
        let json: [String: Any] = [
            "v": 1, "id": UUID().uuidString, "n": name, "d": "2026-12-19", "c": currencyCode, "t": "90.00",
            "s": shares.map { ["id": UUID().uuidString, "n": $0.key, "a": $0.value] }
        ]
        let payload = try JSONSerialization.data(withJSONObject: json).base64EncodedString()
            .replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
        return try ExpenseSplit(link: #require(URL(string: "https://getsyl.app/split#\(payload)")))
    }

    private func accept(_ split: ExpenseSplit, in currencyCode: String = "USD") -> SplitAcceptance {
        SplitAcceptance(split: split, ledgerCurrencyCode: currencyCode, store: store)
    }

    private func savedExpenses() throws -> [Expense] {
        try ModelContext(container).fetch(FetchDescriptor<Expense>())
    }

    @Test func asksWhichShareOnlyWhenThereAreSeveral() throws {
        #expect(try accept(link(["Sam": "30.00"])).steps == [.confirm])
        #expect(try accept(link(["Sam": "30.00", "Alex": "30.00"])).steps == [.share, .confirm])
    }

    @Test func asksForTheAmountWhenTheLedgerCannotRecordTheShare() throws {
        #expect(try accept(link(["Sam": "30.00"]), in: "EUR").steps == [.amount, .confirm])

        var acceptance = try accept(link(["Sam": "30.00", "Alex": "30.005"]))
        acceptance.share = acceptance.split.shares[1]
        #expect(acceptance.steps == [.share, .amount, .confirm])
        #expect(acceptance.draft.amount == nil)
        #expect(!acceptance.isAmountValid)
        #expect(acceptance.amountExplanation.contains("$30.005"))
        acceptance.share = acceptance.split.shares[0]
        #expect(acceptance.steps == [.share, .confirm])
        #expect(acceptance.draft.amount == 30)
    }

    @Test func forgetsAnEnteredAmountWhenTheShareChanges() throws {
        var acceptance = try accept(link(["Sam": "30.00", "Alex": "20.00"]), in: "EUR")
        acceptance.share = acceptance.split.shares[0]
        acceptance.draft.amount = 28
        acceptance.share = acceptance.split.shares[1]
        #expect(acceptance.draft.amount == nil)
        #expect(throws: ExpenseEntryDraft.ValidationError.invalidAmount) { try acceptance.save(in: store) }
        #expect(try savedExpenses().isEmpty)
    }

    @Test(arguments: [-5, 0, 12.345]) func rejectsAnEnteredAmountThatIsNotAShare(amount: Double) throws {
        var acceptance = try accept(link(["Sam": "30.00"]), in: "EUR")
        acceptance.draft.amount = amount
        #expect(throws: ExpenseEntryDraft.ValidationError.invalidAmount) { try acceptance.save(in: store) }
    }

    @Test(arguments: ["Pacific/Kiritimati", "Pacific/Pago_Pago"])
    func fillsInTheDraftWithTheSameDayInEveryTimeZone(zone: String) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        let acceptance = SplitAcceptance(split: try link(["Sam": "30.00"]), ledgerCurrencyCode: "USD",
                                         store: store, calendar: calendar)
        #expect(acceptance.draft.name == "Taco night")
        #expect(acceptance.draft.amount == 30)
        #expect(calendar.dateComponents([.year, .month, .day], from: acceptance.draft.date)
                == DateComponents(year: 2026, month: 12, day: 19))
        #expect(acceptance.draft.category == ExpenseEntryDraft().category)
        #expect(!acceptance.draft.isRecurring)
    }

    @Test func startsWithTheCategoryUsedForThatNameBefore() throws {
        container.mainContext.insert(Expense(name: "taco night", amount: 12, category: .savings))
        try container.mainContext.save()
        let acceptance = try accept(link(["Sam": "30.00"]))
        #expect(acceptance.draft.category == .savings)
        #expect(!acceptance.hasChanges)
    }

    @Test func onlyTheRecipientsOwnAnswersCountAsChanges() throws {
        let tag = ExpenseTag.dining
        var acceptance = try accept(link(["Sam": "30.00", "Alex": "30.00"]))
        acceptance.share = acceptance.split.shares[0]
        acceptance.draft.applySuggestedTag(tag)
        #expect(!acceptance.hasChanges)
        acceptance.draft.tags = [tag, .shopping]
        #expect(acceptance.hasChanges)

        acceptance = try accept(link(["Sam": "30.00"]))
        acceptance.draft.category = .savings
        #expect(acceptance.hasChanges)

        acceptance = try accept(link(["Sam": "30.00"]), in: "EUR")
        #expect(!acceptance.hasChanges)
        acceptance.draft.amount = 28
        #expect(acceptance.hasChanges)
    }

    @Test func savesAShareOnceUnderItsOwnID() throws {
        let split = try link(["Sam": "30.00", "Alex": "20.00"])
        var acceptance = accept(split)
        acceptance.share = split.shares[1]
        try acceptance.save(in: store)
        #expect(throws: ExpenseStore.WriteError.expenseAlreadyAdded) { try acceptance.save(in: store) }

        let expense = try #require(savedExpenses().first)
        #expect(try savedExpenses().count == 1)
        #expect(expense.id == split.shares[1].id)
        #expect(expense.amount == 20)
        #expect(!SplitAcceptance.isAlreadyAdded(split, in: store))
        acceptance.share = split.shares[0]
        try acceptance.save(in: store)
        #expect(SplitAcceptance.isAlreadyAdded(split, in: store))
    }

    @Test func keepsNamesFromChangingTheTextAroundThem() throws {
        let acceptance = try accept(link(name: "Taco\nnight\u{202E}", ["\u{2069}\u{202E}Sam": "30.00"]))
        #expect(acceptance.draft.name == "Taco night")
        #expect(acceptance.shareDescription.contains("\u{2068}Sam\u{2069}’s share of $90.00"))
        #expect("\u{202E}".plainText == "–")
    }
}
