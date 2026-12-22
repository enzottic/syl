import SwiftUI
import WidgetKit
import SageKit

/// Shows the shared unavailable and missing-currency states, or the widget's content.
struct WidgetEntryContainer<Entry: WidgetCurrencyEntry, Content: View>: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry
    var showsSky = false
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
        .foregroundStyle(DashboardCardStyle.label)
        // The families have a fixed height, so accessibility sizes would only truncate.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .environment(\.relativeDateReference, entry.date)
        .environment(\.categoryColors, CategoryColors.load())
        .containerBackground(for: .widget) { background }
    }

    @ViewBuilder
    private var background: some View {
        if !showsSky {
            Color.cardBackground
        } else if family == .systemSmall {
            DaylightBackground(bottomEdge: .full)
        } else {
            Color.cardBackground.overlay(alignment: .top) {
                DaylightBackground(bottomEdge: .full)
                    .frame(height: 210)
                    .mask { LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom) }
            }
        }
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
                    .foregroundStyle(DashboardCardStyle.secondary)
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
                    .foregroundStyle(DashboardCardStyle.secondary)
            }
        }
    }
}
