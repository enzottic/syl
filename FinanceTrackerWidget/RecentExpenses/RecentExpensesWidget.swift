import SwiftUI
import WidgetKit
import SageKit

struct RecentExpensesEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: RecentExpensesEntry

    var body: some View {
        let large = family == .systemLarge
        VStack(spacing: 4) {
            WidgetHeader(widget: .recentExpenses, detail: Text("Today \(entry.todayTotal.currencyString(code: entry.code))"),
                         large: large)
            if entry.expenses.isEmpty {
                WidgetMessage(text: "No expenses yet. Add one in Syl.")
            } else {
                WidgetExpenseRows(expenses: Array(entry.expenses.prefix(large ? 5 : 3)), code: entry.code, compact: !large)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }
}

struct RecentExpensesWidget: Widget {
    let kind: String = "SageRecentExpensesWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SpendingTimeline(preview: RecentExpensesEntry.preview, load: RecentExpensesEntry.load)) { entry in
            WidgetEntryContainer(entry: entry) {
                RecentExpensesEntryView(entry: entry)
            }
        }
        .configurationDisplayName("Recent Expenses")
        .description("View your most recent expenses.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

#Preview(as: .systemMedium) {
    RecentExpensesWidget()
} timeline: {
    RecentExpensesEntry.preview
}

#Preview("Large", as: .systemLarge) {
    RecentExpensesWidget()
} timeline: {
    RecentExpensesEntry.preview
}
