import Foundation
import SageKit
import SwiftData
import Testing

@Suite("Split draft")
@MainActor
struct SplitDraftTests {
    private func draft(
        _ amount: Double = 90, currency: String = "USD", locale: String = "en_US", people: [String] = ["Sam", "Alex"]
    ) throws -> SplitDraft {
        var draft = try #require(SplitDraft(expenseName: "Taco night", amount: amount, date: .now,
                                            currencyCode: currency, locale: Locale(identifier: locale)))
        for name in people {
            draft.newPersonName = name
            draft.addPerson()
        }
        return draft
    }

    @Test
    func equalSplitFollowsPeopleAndKeepsLeftoverCentsWithThePayer() throws {
        var draft = try draft(100)
        #expect(draft.payerShare == Decimal(string: "33.34"))
        #expect(try draft.split().shares.map(\.amount) == [Decimal(string: "33.33"), Decimal(string: "33.33")])
        draft.removePerson(draft.people[0].id)
        #expect(draft.payerShare == 50)
        #expect(try draft.split().shares.map(\.name) == ["Alex"])
    }

    @Test
    func customStartsFromTheEqualAmountsAndUpdatesThePayerWhileTyping() throws {
        var draft = try draft()
        draft.mode = .custom
        #expect(draft.people.map(\.amountText) == ["30.00", "30.00"])
        draft.people[0].amountText = "45"
        draft.people[1].amountText = "20.5"
        #expect(draft.problem == nil)
        #expect(draft.payerShare == 24.5)

        draft.mode = .equally
        #expect(draft.payerShare == 30)
        draft.mode = .custom
        #expect(draft.people.map(\.amountText) == ["30.00", "30.00"])
    }

    @Test
    func problemsSayWhatIsMissing() throws {
        var draft = try draft(people: [])
        #expect(draft.problem == ExpenseSplitError.nobodyAdded.localizedDescription)
        draft.newPersonName = " Sam "
        draft.addPerson()
        #expect(draft.problem == nil && draft.people.map(\.name) == ["Sam"])

        draft.mode = .custom
        draft.newPersonName = "Alex"
        draft.addPerson()
        #expect(draft.problem == ExpenseSplitError.missingAmount.localizedDescription)
        for text in ["30.005", "-5", "abc", "1.2.3"] {
            draft.people[1].amountText = text
            #expect(draft.problem == ExpenseSplitError.invalidAmount.localizedDescription, "\(text)")
        }
        draft.people[1].amountText = "45"
        #expect(draft.problem == ExpenseSplitError.nothingLeftForPayer(currencyCode: "USD").localizedDescription)
        draft.people[1].amountText = "60"
        #expect(draft.payerShare == 0)
    }

    @Test
    func aTypedNameThatWasNotAddedBlocksSavingSoNobodyIsLeftOut() throws {
        var draft = try draft(people: ["Sam"])
        draft.newPersonName = "Alex"
        #expect(draft.problem != nil)
        draft.newPersonName = "  "
        #expect(draft.problem == nil)
        draft.addPerson()
        #expect(draft.people.count == 1)
    }

    @Test
    func amountsUseTheLocaleAndTheCurrencysDigits() throws {
        var euros = try draft(currency: "EUR", locale: "de_DE")
        euros.mode = .custom
        #expect(euros.people[0].amountText == "30,00")
        #expect(euros.currencySymbol == ("€", false))
        euros.people[0].amountText = "12,50"
        #expect(euros.payerShare == 47.5)

        var yen = try draft(1000, currency: "JPY")
        yen.mode = .custom
        #expect(yen.people[0].amountText == "333" && yen.payerShare == 334)
        #expect(yen.currencySymbol == ("¥", true))
        yen.people[0].amountText = "333.5"
        #expect(yen.problem == ExpenseSplitError.invalidAmount.localizedDescription)
    }

    @Test(arguments: [-90, 0, 90.005, .nan])
    func refundsAndInvalidAmountsCannotBeSplit(amount: Double) {
        #expect(SplitDraft(expenseName: "Taco night", amount: amount, date: .now, currencyCode: "USD") == nil)
    }

    @Test
    func savingUpdatesTheExpenseAScreenIsShowing() throws {
        let container = try SageModelContainer.make(for: .test)
        let expense = Expense(name: "Taco night", amount: 90, note: "Patio")
        container.mainContext.insert(expense)
        try container.mainContext.save()

        let shared = try ExpenseStore(modelContainer: container).saveSplit(draft(), ofExpenseWithID: expense.id)

        #expect(try ExpenseSplit(link: shared.link) == shared.split)
        #expect(expense.amount == 30)
        #expect(expense.note == "Patio\n" + shared.split.note())
    }

    @Test
    func aSplitThatCannotBeSentLeavesTheExpenseAlone() throws {
        let container = try SageModelContainer.make(for: .test)
        let expense = Expense(name: "Taco night", amount: 90)
        container.mainContext.insert(expense)
        try container.mainContext.save()
        let tooLong = try draft(people: (0..<20).map { _ in String(repeating: "🧑‍🍳", count: 200) })
        #expect(tooLong.problem == nil)

        #expect(throws: ExpenseSplit.LinkError.tooLong) {
            try ExpenseStore(modelContainer: container).saveSplit(tooLong, ofExpenseWithID: expense.id)
        }
        let saved = try #require(ModelContext(container).fetch(FetchDescriptor<Expense>()).first)
        #expect(saved.amount == 90 && saved.note.isEmpty)
    }
}
