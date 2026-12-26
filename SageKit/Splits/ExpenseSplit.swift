import Foundation

/// One expense shared by the person who paid and everyone in `shares`. It can't be created in a state that can't be sent.
public struct ExpenseSplit: Equatable, Sendable {
    public struct Share: Equatable, Identifiable, Sendable {
        public let id: UUID
        public var name: String
        /// Zero until someone enters an amount.
        public var amount: Decimal

        public init(id: UUID = UUID(), name: String, amount: Decimal = 0) {
            self.id = id
            self.name = name
            self.amount = amount
        }
    }

    public static let maximumShares = 20
    public static let maximumNameLength = 200

    public let id: UUID
    public let name: String
    public let day: Day
    public let currencyCode: String
    public let total: Decimal
    /// Everyone's share except the payer's.
    public let shares: [Share]

    public var payerShare: Decimal { Self.payerShare(of: total, after: shares) }

    public init(
        id: UUID = UUID(), name: String, day: Day, currencyCode: String, total: Decimal, shares: [Share]
    ) throws(Problem) {
        try self.init(id: id, name: name, day: day, currencyCode: currencyCode, total: total, shares: shares,
                      requiresLedgerPrecision: true)
    }

    /// A link can come from a device that gives the currency more digits than this one does.
    init(
        id: UUID, name: String, day: Day, currencyCode: String, total: Decimal, shares: [Share],
        requiresLedgerPrecision: Bool
    ) throws(Problem) {
        func isValid(_ amount: Decimal) -> Bool {
            !requiresLedgerPrecision || MonetaryAmount.ledgerValue(amount, currencyCode: currencyCode) != nil
        }
        guard LedgerCurrency.validatedCode(currencyCode) != nil, total > 0,
              total <= Decimal(MonetaryAmount.maximumMagnitude), isValid(total) else { throw .invalidAmount }
        guard !shares.isEmpty else { throw .nobodyAdded }
        guard shares.count <= Self.maximumShares else { throw .tooManyPeople }
        guard Set(shares.map(\.id)).count == shares.count else { throw .repeatedShare }
        guard Self.payerShare(of: total, after: shares) > 0 else {
            throw .nothingLeftForPayer(currencyCode: currencyCode)
        }
        guard shares.allSatisfy({ $0.amount > 0 }) else { throw .missingAmount }
        guard shares.allSatisfy({ isValid($0.amount) }) else { throw .invalidAmount }

        self.id = id
        self.name = try Self.validated(name)
        self.day = day
        self.currencyCode = currencyCode
        self.total = total
        self.shares = try shares.map { share throws(Problem) in
            Share(id: share.id, name: try Self.validated(share.name), amount: share.amount)
        }
    }

    private static func validated(_ name: String) throws(Problem) -> String {
        guard name.count <= maximumNameLength else { throw .nameTooLong }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw .missingName }
        return trimmed
    }

    /// What each other person owes in an equal split. The payer keeps the leftover minor units.
    public static func equalShare(
        of total: Decimal, withOthers count: Int, currencyCode: String
    ) throws(Problem) -> Decimal {
        guard count > 0 else { throw .nobodyAdded }
        var exact = total / Decimal(count + 1)
        var share = Decimal.zero
        NSDecimalRound(&share, &exact, LedgerCurrency.fractionDigits(for: currencyCode), .down)
        guard share > 0 else { throw .tooSmall }
        return share
    }

    /// Zero or less when the others already owe the whole total.
    public static func payerShare(of total: Decimal, after shares: [Share]) -> Decimal {
        shares.reduce(total) { $0 - $1.amount }
    }

    /// Nil when the ledger can't record this share exactly, so the recipient has to enter an amount.
    public func ledgerAmount(of share: Share, ledgerCurrencyCode: String) -> Double? {
        guard ledgerCurrencyCode == currencyCode,
              MonetaryAmount.ledgerValue(share.amount, currencyCode: currencyCode) != nil else { return nil }
        return share.amount.doubleValue
    }

    /// Shows every digit, even when a link has more than this currency normally uses.
    public func currencyString(_ amount: Decimal) -> String {
        amount.formatted(.currency(code: currencyCode).precision(.fractionLength(fractionDigits)))
    }

    var fractionDigits: ClosedRange<Int> {
        let digits = LedgerCurrency.fractionDigits(for: currencyCode)
        return digits...max(digits, Self.maximumLinkFractionDigits)
    }

    /// The payer's note, which is the only record of the original total.
    public func note(addedTo existing: String = "") -> String {
        let people = shares.map(\.name).formatted(.list(type: .and))
        let line = "Split \(currencyString(total)) with \(people)"
        return existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? line : "\(existing)\n\(line)"
    }

    public enum Problem: LocalizedError, Equatable {
        case invalidAmount
        case nobodyAdded
        case tooManyPeople
        case repeatedShare
        case missingName
        case nameTooLong
        case missingAmount
        case nothingLeftForPayer(currencyCode: String)
        case tooSmall

        public var errorDescription: String? {
            switch self {
            case .invalidAmount: MonetaryAmount.validationMessage
            case .nobodyAdded: "Add someone to split with."
            case .tooManyPeople: "You can split with up to \(maximumShares) people."
            case .repeatedShare: "Each person can only have one share."
            case .missingName: "Enter a name for the expense and each person."
            case .nameTooLong: "Names can have up to \(maximumNameLength) characters."
            case .missingAmount: "Enter an amount for each person."
            case .nothingLeftForPayer(let currencyCode):
                "Leave more than \(0.0.currencyString(code: currencyCode)) for your share."
            case .tooSmall: "This amount is too small to split with this many people."
            }
        }
    }
}
