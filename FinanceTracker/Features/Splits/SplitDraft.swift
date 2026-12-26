import Foundation
import SageKit

/// Who shares an expense and for how much, while it's still being decided.
struct SplitDraft: Identifiable {
    enum Mode: Hashable { case equally, custom }

    struct Person: Identifiable {
        let id = UUID()
        let name: String
        /// What was typed in Custom.
        var amountText = ""
    }

    let id = UUID()
    let expenseName: String
    /// Kept exactly as recorded, because saving checks that the expense still has it.
    let amount: Double
    let total: Decimal
    let currencyCode: String
    private let day: ExpenseSplit.Day
    private let locale: Locale

    var people: [Person] = []
    var newPersonName = ""
    var mode = Mode.equally {
        didSet {
            guard mode == .custom, oldValue == .equally, let share = try? equalShare() else { return }
            for index in people.indices { people[index].amountText = text(for: share) }
        }
    }

    /// Nil when the expense can't be split, such as a refund.
    /// Custom amounts from `previous` stay as typed, so a new total changes only the payer's share.
    init?(
        expenseName: String, amount: Double, date: Date, currencyCode: String, locale: Locale = .current,
        keepingPeopleFrom previous: SplitDraft? = nil
    ) {
        guard let total = MonetaryAmount.decimalValue(amount, currencyCode: currencyCode), total > 0,
              let day = ExpenseSplit.Day(containing: date) else { return nil }
        self.expenseName = expenseName
        self.amount = amount
        self.total = total
        self.currencyCode = currencyCode
        self.day = day
        self.locale = locale
        guard let previous else { return }
        people = previous.people
        newPersonName = previous.newPersonName
        mode = previous.mode
    }

    var isUntouched: Bool { people.isEmpty && trimmedNewName.isEmpty }

    /// What's missing, or nil when the split is ready.
    var problem: String? {
        do {
            _ = try split()
            return trimmedNewName.isEmpty ? nil : "Add the new person or clear their name."
        } catch {
            return error.localizedDescription
        }
    }

    /// Never below zero, even while the others' amounts add up to more than the total.
    var payerShare: Decimal { max(0, people.reduce(total) { $0 - share(of: $1) }) }

    /// Zero until there's an amount that can be read.
    func share(of person: Person) -> Decimal { (try? amount(for: person)) ?? 0 }

    mutating func addPerson() {
        guard !trimmedNewName.isEmpty else { return }
        people.append(Person(name: trimmedNewName))
        newPersonName = ""
    }

    mutating func removePerson(_ id: Person.ID) {
        people.removeAll { $0.id == id }
    }

    func split() throws(ExpenseSplitError) -> ExpenseSplit {
        let shares = try people.map { person throws(ExpenseSplitError) in
            ExpenseSplit.Share(id: person.id, name: person.name, amount: try amount(for: person))
        }
        return try ExpenseSplit(id: id, name: expenseName, day: day, currencyCode: currencyCode,
                                total: total, shares: shares)
    }

    func currencyString(_ amount: Decimal) -> String {
        amount.formatted(.currency(code: currencyCode).locale(locale))
    }

    func text(for amount: Decimal) -> String {
        let digits = LedgerCurrency.fractionDigits(for: currencyCode)
        return amount.formatted(.number.locale(locale).grouping(.never).precision(.fractionLength(digits)))
    }

    /// The symbol, and whether this locale writes it before the number.
    var currencySymbol: (text: String, isLeading: Bool) {
        let text = Decimal.zero.formatted(.currency(code: currencyCode).locale(locale).attributed)
        guard let run = text.runs[\.numberSymbol].first(where: { $0.0 == .currency }) else { return (currencyCode, true) }
        return (String(text[run.1].characters), run.1.lowerBound == text.startIndex)
    }

    private var trimmedNewName: String { newPersonName.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func equalShare() throws(ExpenseSplitError) -> Decimal {
        try ExpenseSplit.equalShare(of: total, withOthers: people.count, currencyCode: currencyCode)
    }

    private func amount(for person: Person) throws(ExpenseSplitError) -> Decimal {
        guard mode == .custom else { return try equalShare() }
        let text = person.amountText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return 0 }
        guard let amount = AmountInput.parse(text, locale: locale), amount >= 0 else { throw .invalidAmount }
        guard amount > 0 else { return 0 }
        guard let share = MonetaryAmount.decimalValue(amount, currencyCode: currencyCode) else { throw .invalidAmount }
        return share
    }
}
