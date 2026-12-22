import SwiftUI
import WidgetKit
import SageKit

struct TopTagsEntryView: View {
    let entry: LedgerEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(widget: .mostSpentTags)
            if entry.tags.isEmpty {
                WidgetMessage(text: "No tagged expenses this month")
            }
            ForEach(entry.tags) { tag in
                Spacer(minLength: 0)
                HStack(spacing: 9) {
                    DashboardRowIcon(glyph: tag.glyph, color: tag.color, compact: true)
                        .widgetAccentable()
                    VStack(alignment: .leading, spacing: 0) {
                        Text(tag.name).font(DashboardCardStyle.action)
                        Text(tag.amount.currencyString(code: entry.code))
                            .font(.caption2.weight(.medium).monospacedDigit())
                            .foregroundStyle(DashboardCardStyle.secondary)
                    }
                }
                .lineLimit(1)
                .accessibilityElement(children: .combine)
            }
            if entry.tags.count < 3 { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TopTagsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SageTopTagsWidget", provider: SpendingTimeline(preview: LedgerEntry.preview, load: LedgerEntry.load)) { entry in
            WidgetEntryContainer(entry: entry) { TopTagsEntryView(entry: entry) }
        }
        .configurationDisplayName("Top Tags")
        .description("See the tags you spent the most on this month.")
        .supportedFamilies([.systemSmall])
    }
}

#Preview(as: .systemSmall) { TopTagsWidget() } timeline: { LedgerEntry.preview }
