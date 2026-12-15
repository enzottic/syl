import SwiftUI
import WidgetKit
import SageKit

struct RecentExpensesEntryView: View {
    let entry: RecentExpensesEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Recent")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("Today \(entry.currencyString(entry.todayTotal))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)

            if entry.expenses.isEmpty {
                Spacer()
                Text("No expenses yet. Add one in Syl.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(entry.expenses.prefix(3)) { expense in
                        RecentExpenseRow(expense: expense, entry: entry)
                            .frame(maxHeight: .infinity)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
        .description(Text("View your most recent expenses"))
        .supportedFamilies([.systemMedium])
    }
}

#Preview(as: .systemMedium) {
    RecentExpensesWidget()
} timeline: {
    RecentExpensesEntry.preview
}
