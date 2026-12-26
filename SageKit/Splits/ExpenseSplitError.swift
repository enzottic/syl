import Foundation

public enum ExpenseSplitError: LocalizedError, Equatable {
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
        case .tooManyPeople: "You can split with up to \(ExpenseSplit.maximumShares) people."
        case .repeatedShare: "Each person can only have one share."
        case .missingName: "Enter a name for the expense and each person."
        case .nameTooLong: "Names can have up to \(ExpenseSplit.maximumNameLength) characters."
        case .missingAmount: "Enter an amount for each person."
        case .nothingLeftForPayer(let currencyCode):
            "Leave more than \(0.0.currencyString(code: currencyCode)) for your share."
        case .tooSmall: "This amount is too small to split with this many people."
        }
    }
}
