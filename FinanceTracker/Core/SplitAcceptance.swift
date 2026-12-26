import Foundation
import SageKit

/// One person's answers while adding their share of a split. They choose the category and tags; the link sets the rest.
@MainActor
struct SplitAcceptance {
    enum Step: Int { case share, amount, confirm }

    let split: ExpenseSplit
    let ledgerCurrencyCode: String
    var draft = ExpenseEntryDraft()
    private let initialCategory: ExpenseCategory

    var share: ExpenseSplit.Share? {
        didSet { if share != oldValue { draft.amount = ledgerAmount } }
    }

    init(split: ExpenseSplit, ledgerCurrencyCode: String, store: ExpenseStore, calendar: Calendar = .current) {
        self.split = split
        self.ledgerCurrencyCode = ledgerCurrencyCode
        draft.name = split.name.plainText
        draft.date = split.day.date(in: calendar)
        if let category = try? store.inferredCategory(forName: draft.name, tagID: nil) { draft.category = category }
        initialCategory = draft.category
        if split.shares.count == 1 {
            share = split.shares.first
            draft.amount = ledgerAmount
        }
    }

    var steps: [Step] {
        var steps: [Step] = []
        if split.shares.count > 1 { steps.append(.share) }
        if needsAmount { steps.append(.amount) }
        return steps + [.confirm]
    }

    /// The share is in another currency, or has more digits than this ledger records.
    var needsAmount: Bool { share != nil && ledgerAmount == nil }

    private var ledgerAmount: Double? {
        share.flatMap { split.ledgerAmount(of: $0, ledgerCurrencyCode: ledgerCurrencyCode) }
    }

    /// Choosing a share or getting a tag suggestion isn't worth a warning before closing.
    var hasChanges: Bool {
        draft.category != initialCategory
            || !(draft.tags.isEmpty || draft.hasOnlySuggestedTag)
            || (needsAmount && draft.amount != nil)
    }

    /// A share can't be a refund.
    var isAmountValid: Bool {
        draft.amount.map { MonetaryAmount.isValid($0, currencyCode: ledgerCurrencyCode, requiresPositive: true) } ?? false
    }

    func save(in store: ExpenseStore) throws {
        guard let share, isAmountValid else { throw ExpenseEntryDraft.ValidationError.invalidAmount }
        try store.save(draft, id: share.id, currencyCode: ledgerCurrencyCode)
    }

    static func isAlreadyAdded(_ split: ExpenseSplit, in store: ExpenseStore) -> Bool {
        let added = (try? store.fetchExpenses(with: split.shares.map(\.id))) ?? []
        return Set(added.map(\.id)).isSuperset(of: split.shares.map(\.id))
    }
}

/// Plain strings, so nothing from the link is read as Markdown or a localization key.
extension SplitAcceptance {
    var summary: String {
        String(localized: "\(draft.name.isolated) · \(split.currencyString(split.total)) split \(split.shares.count + 1) ways")
    }

    var shareDescription: String {
        let name = (share?.name ?? "").plainText.isolated
        return String(localized: "\(dayText) · \(name)’s share of \(split.currencyString(split.total))")
    }

    var amountQuestion: String {
        String(localized: "What’s your share in \(Self.currencyName(ledgerCurrencyCode))?")
    }

    var amountExplanation: String {
        let amount = split.currencyString(share?.amount ?? 0)
        return split.currencyCode == ledgerCurrencyCode
            ? String(localized: "Yours is \(amount), which has more decimal places than Syl can save.")
            : String(localized: "This split is in \(Self.currencyName(split.currencyCode)) and yours is \(amount). Syl doesn’t convert currencies.")
    }

    private var dayText: String {
        let format = Date.FormatStyle.dateTime.weekday(.abbreviated).month(.abbreviated).day()
        let isThisYear = Calendar.current.isDate(draft.date, equalTo: .now, toGranularity: .year)
        return draft.date.formatted(isThisYear ? format : format.year())
    }

    /// The plural name, such as "euros".
    private static func currencyName(_ code: String) -> String {
        let text = Decimal(2).formatted(.currency(code: code).presentation(.fullName).attributed)
        return text.runs.first { $0.numberSymbol == .currency }.map { String(text[$0.range].characters) } ?? code
    }
}

extension String {
    /// One line, without the invisible characters that can display later text, such as an amount, in another order.
    var plainText: String {
        let reordering: [ClosedRange<Unicode.Scalar>] = ["\u{202A}"..."\u{202E}", "\u{2066}"..."\u{2069}"]
        let visible = unicodeScalars.filter { scalar in !reordering.contains { $0.contains(scalar) } }
        let line = String(String.UnicodeScalarView(visible)).split(whereSeparator: \.isNewline).joined(separator: " ")
        return line.isEmpty ? "–" : line
    }

    /// Keeps a right-to-left name from moving the text around it.
    fileprivate var isolated: String { "\u{2068}\(self)\u{2069}" }
}
