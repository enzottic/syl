import Foundation
import SageKit
import SwiftData
import Testing

@Suite("Accepting a split")
@MainActor
struct AcceptSplitTests {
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

    private func savedExpenses() throws -> [Expense] {
        try ModelContext(container).fetch(FetchDescriptor<Expense>())
    }

    @Test(arguments: ["Pacific/Kiritimati", "Pacific/Pago_Pago"])
    func fillsInTheDraftWithTheSameDayInEveryTimeZone(zone: String) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        let draft = ExpenseEntryDraft(split: try link(["Sam": "30.00"]), store: store, calendar: calendar)
        #expect(draft.name == "Taco night")
        #expect(draft.amount == nil)
        #expect(calendar.dateComponents([.year, .month, .day], from: draft.date)
                == DateComponents(year: 2026, month: 12, day: 19))
        #expect(draft.category == ExpenseEntryDraft().category)
        #expect(!draft.isRecurring)
    }

    @Test func startsWithTheCategoryUsedForThatNameBefore() throws {
        container.mainContext.insert(Expense(name: "taco night", amount: 12, category: .savings))
        try container.mainContext.save()
        let draft = try ExpenseEntryDraft(split: link(["Sam": "30.00"]), store: store)
        #expect(draft.category == .savings)
        #expect(!draft.hasChosenCategoryOrTags)
    }

    @Test func suggestionsAreNotChoices() throws {
        let tag = ExpenseTag.dining
        let original = try ExpenseEntryDraft(split: link(["Sam": "30.00"]), store: store)
        var draft = original
        draft.applySuggestedTag(tag)
        #expect(!draft.hasChosenCategoryOrTags)
        draft.tags = [tag, .shopping]
        #expect(draft.hasChosenCategoryOrTags)

        draft = original
        draft.tags = [tag]
        #expect(draft.hasChosenCategoryOrTags)

        draft = original
        draft.category = .savings
        #expect(draft.hasChosenCategoryOrTags)
    }

    @Test func savesAShareOnceUnderItsOwnID() throws {
        let split = try link(["Sam": "30.00", "Alex": "20.00"])
        var draft = ExpenseEntryDraft(split: split, store: store)
        draft.amount = 20
        try store.save(draft, id: split.shares[1].id, currencyCode: "USD")
        #expect(throws: ExpenseStore.WriteError.expenseAlreadyAdded) {
            try store.save(draft, id: split.shares[1].id, currencyCode: "USD")
        }

        let expense = try #require(savedExpenses().first)
        #expect(try savedExpenses().count == 1)
        #expect(expense.id == split.shares[1].id)
        #expect(expense.amount == 20)
        #expect(try !store.containsEveryShare(of: split))
        try store.save(draft, id: split.shares[0].id, currencyCode: "USD")
        #expect(try store.containsEveryShare(of: split))
    }

    @Test func explainsWhyTheAmountIsNeeded() throws {
        let split = try link(["Sam": "30.005"])
        #expect(split.amountExplanation(for: split.shares[0], ledgerCurrencyCode: "USD").contains("$30.005, which has more decimal"))
        #expect(split.amountExplanation(for: split.shares[0], ledgerCurrencyCode: "EUR").contains("convert currencies"))
    }

    @Test func keepsNamesFromChangingTheTextAroundThem() throws {
        let split = try link(name: "Taco\nnight\u{202E}", ["\u{2069}\u{202E}Sam": "30.00"])
        #expect(ExpenseEntryDraft(split: split, store: store).name == "Taco night")
        #expect(split.summary.contains("\u{2068}Taco night\u{2069}"))
        #expect(split.description(of: split.shares[0]).contains("\u{2068}Sam\u{2069}’s share of $90.00"))
        #expect("\u{202E}".plainText == "–")
    }
}
