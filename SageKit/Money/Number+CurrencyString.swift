import Foundation

public extension Double {
    /// Pass an observed currency code from app views so currency changes refresh the display.
    func currencyString(code: String) -> String {
        formatted(.currency(code: code))
    }

    func currencyStringRounded(code: String) -> String {
        formatted(.currency(code: code).precision(.fractionLength(0)))
    }

    func budgetCurrencyString(code: String) -> String {
        self == rounded() ? currencyStringRounded(code: code) : currencyString(code: code)
    }

    var currencyString: String {
        guard let code = LedgerCurrency.currentCode else {
            return "\(self.formatted()) (currency not confirmed)"
        }
        return currencyString(code: code)
    }
}

public extension Int {
    func currencyString(code: String) -> String {
        formatted(.currency(code: code).precision(.fractionLength(0)))
    }
}
