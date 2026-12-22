import SwiftUI
import WidgetKit
import SageKit

struct UpcomingExpensesEntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.categoryColors) private var colors
    let entry: LedgerEntry

    var body: some View {
        let small = family == .systemSmall
        VStack(alignment: .leading, spacing: 4) {
            WidgetHeader(widget: .upcomingRecurring, title: small ? "Upcoming" : nil, detail: small ? nil : monthTotal)
            if entry.upcoming.isEmpty {
                WidgetMessage(text: "No upcoming expenses")
            } else if small {
                next(entry.upcoming[0])
            } else {
                WidgetExpenseRows(expenses: entry.upcoming, code: entry.code, compact: true)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }

    private var monthTotal: Text? {
        guard entry.upcomingThisMonth > 0 else { return nil }
        return Text("\(entry.upcomingThisMonth.currencyString(code: entry.code)) due")
    }

    private func next(_ expense: ExpenseSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            HStack(spacing: 9) {
                DashboardRowIcon(glyph: expense.glyph ?? .symbol(expense.category.symbolName),
                                 color: expense.tagColor ?? expense.category.color(in: colors))
                    .widgetAccentable()
                expense.date.dayLabel(relativeTo: entry.date)
                    .font(DashboardCardStyle.action)
            }
            Spacer(minLength: 0)
            Text(expense.name)
                .font(DashboardCardStyle.detail)
                .foregroundStyle(DashboardCardStyle.secondary)
            Text(expense.amount.currencyString(code: entry.code))
                .font(.title2.bold().monospacedDigit())
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }
}

struct UpcomingExpensesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SageUpcomingExpensesWidget", provider: SpendingTimeline(preview: LedgerEntry.preview, load: LedgerEntry.load)) { entry in
            WidgetEntryContainer(entry: entry) { UpcomingExpensesEntryView(entry: entry) }
        }
        .configurationDisplayName("Upcoming Expenses")
        .description("See which recurring expenses are due next.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#Preview("Small", as: .systemSmall) { UpcomingExpensesWidget() } timeline: { LedgerEntry.preview }
#Preview("Medium", as: .systemMedium) { UpcomingExpensesWidget() } timeline: { LedgerEntry.preview }
