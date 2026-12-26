import Foundation
import SageKit

/// What someone adding their share reads. Plain strings, so nothing from the link is read as Markdown or a localization key.
extension ExpenseSplit {
    var summary: String {
        String(localized: "\(name.plainText.isolated) · \(currencyString(total)) split \(shares.count + 1) ways")
    }

    func description(of share: Share) -> String {
        String(localized: "\(dayText) · \(share.name.plainText.isolated)’s share of \(currencyString(total))")
    }

    static func amountQuestion(ledgerCurrencyCode: String) -> String {
        String(localized: "What’s your share in \(currencyName(ledgerCurrencyCode))?")
    }

    /// Why the ledger can't use the amount in the link.
    func amountExplanation(for share: Share, ledgerCurrencyCode: String) -> String {
        let amount = currencyString(share.amount)
        return currencyCode == ledgerCurrencyCode
            ? String(localized: "Yours is \(amount), which has more decimal places than Syl can save.")
            : String(localized: "This split is in \(Self.currencyName(currencyCode)) and yours is \(amount). Syl doesn’t convert currencies.")
    }

    private var dayText: String {
        let date = day.date()
        let format = Date.FormatStyle.dateTime.weekday(.abbreviated).month(.abbreviated).day()
        let isThisYear = Calendar.current.isDate(date, equalTo: .now, toGranularity: .year)
        return date.formatted(isThisYear ? format : format.year())
    }

    /// The plural name, such as "euros".
    private static func currencyName(_ code: String) -> String {
        let text = Decimal(2).formatted(.currency(code: code).presentation(.fullName).attributed)
        return text.runs.first { $0.numberSymbol == .currency }.map { String(text[$0.range].characters) } ?? code
    }
}

private extension String {
    /// Keeps a right-to-left name from moving the text around it.
    var isolated: String { "\u{2068}\(self)\u{2069}" }
}
