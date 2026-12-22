import SwiftUI
import WidgetKit
import SageKit

struct AddExpenseEntry: TimelineEntry {
    let date: Date
}

struct AddExpenseProvider: TimelineProvider {
    func placeholder(in context: Context) -> AddExpenseEntry { AddExpenseEntry(date: .now) }

    func getSnapshot(in context: Context, completion: @escaping (AddExpenseEntry) -> Void) {
        completion(AddExpenseEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AddExpenseEntry>) -> Void) {
        completion(Timeline(entries: [AddExpenseEntry(date: .now)], policy: .never))
    }
}

struct AddExpenseEntryView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode

    #if DEBUG
    static let url = URL(string: "sage-dev://add-expense")
    #else
    static let url = URL(string: "sage://add-expense")
    #endif

    var body: some View {
        // Tinted and clear widgets keep only opacity, so a solid circle would hide the plus.
        let flattened = renderingMode != .fullColor
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "plus")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(flattened ? DashboardCardStyle.label : .onSage)
                .frame(width: 56, height: 56)
                .background(.sage.opacity(flattened ? 0.3 : 1), in: .circle)
                .widgetAccentable()
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Text("Add Expense")
                .font(DashboardCardStyle.title)
                .foregroundStyle(DashboardCardStyle.label)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .fontDesign(.rounded)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .containerBackground(for: .widget) { DaylightBackground(bottomEdge: .full) }
        .widgetURL(Self.url)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

struct AddExpenseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SageAddExpenseWidget", provider: AddExpenseProvider()) { _ in
            AddExpenseEntryView()
        }
        .configurationDisplayName("Add Expense")
        .description("Start a new expense with one tap.")
        .supportedFamilies([.systemSmall])
    }
}

#Preview(as: .systemSmall) { AddExpenseWidget() } timeline: { AddExpenseEntry(date: .now) }
