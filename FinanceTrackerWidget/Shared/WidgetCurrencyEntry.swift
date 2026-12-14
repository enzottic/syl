import SageKit
import SwiftUI
import WidgetKit

protocol WidgetCurrencyEntry: TimelineEntry {
    var currencyCode: String? { get }
    var isUnavailable: Bool { get }
}

extension WidgetCurrencyEntry {
    func currencyString(_ amount: Double) -> String {
        if let currencyCode {
            return amount.formatted(.currency(code: currencyCode))
        }
        return amount.formatted()
    }

    @MainActor
    func widgetContent(@ViewBuilder _ content: () -> some View) -> some View {
        Group {
            if isUnavailable || currencyCode == nil {
                VStack(alignment: .leading, spacing: 6) {
                    if isUnavailable {
                        Image(systemName: "exclamationmark.triangle").accessibilityHidden(true)
                    }
                    Text(isUnavailable ? "Spending unavailable" : "Confirm currency")
                        .font(.caption.weight(.semibold))
                    Text(isUnavailable ? "Open Syl to reload your data." : "Open Syl to confirm your currency.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } else {
                content().privacySensitive()
            }
        }
        .fontDesign(.rounded)
        .environment(\.categoryColors, CategoryColors.load())
        .containerBackground(.sageBackground, for: .widget)
    }
}
