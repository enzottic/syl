import SwiftUI
import WidgetKit
import SageKit

/// Shows the shared unavailable and missing-currency states, or the widget's content.
struct WidgetEntryContainer<Entry: WidgetCurrencyEntry, Content: View>: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry
    @ViewBuilder let content: Content

    var body: some View {
        Group {
            if entry.isUnavailable {
                unavailableView
            } else if entry.currencyCode == nil {
                missingCurrencyView
            } else {
                content
                    .privacySensitive()
            }
        }
        .fontDesign(.rounded)
        .environment(\.categoryColors, CategoryColors.load())
        .containerBackground(.sageBackground, for: .widget)
    }

    @ViewBuilder
    private var unavailableView: some View {
        if family == .systemLarge {
            ContentUnavailableView(
                "Spending unavailable",
                systemImage: "exclamationmark.triangle",
                description: Text("Open Syl to reload your data.")
            )
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "exclamationmark.triangle")
                    .accessibilityHidden(true)
                Text("Spending unavailable")
                    .font(.caption.weight(.semibold))
                Text("Open Syl to reload your data.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var missingCurrencyView: some View {
        if family == .systemLarge {
            ContentUnavailableView(
                "Confirm currency",
                systemImage: "dollarsign.circle",
                description: Text("Open Syl to confirm your currency.")
            )
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("Confirm currency")
                    .font(.caption.weight(.semibold))
                Text("Open Syl to confirm your currency.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
