import Foundation
import WidgetKit

protocol WidgetCurrencyEntry: TimelineEntry {
    var currencyCode: String? { get }
    var isUnavailable: Bool { get }
}

extension WidgetCurrencyEntry {
    /// The container replaces the widget's content when no currency is confirmed.
    var code: String { currencyCode ?? "USD" }

    func currencyString(_ amount: Double) -> String {
        if let currencyCode {
            return amount.formatted(.currency(code: currencyCode))
        }
        return amount.formatted()
    }
}
