import SwiftUI
import WidgetKit
import SageKit

struct ExpenseCalendarEntryView: View {
    let entry: LedgerEntry
    private let calendar = Calendar.current

    var body: some View {
        VStack(spacing: 8) {
            WidgetHeader(widget: .expenseCalendar, title: "\(entry.date, format: .dateTime.month(.wide))",
                         detail: Text("\(entry.spent.currencyStringRounded(code: entry.code)) spent"), large: true)
            HStack(spacing: 4) {
                ForEach(0..<7) { weekday in
                    Text(calendar.veryShortWeekdaySymbols[weekday])
                        .font(DashboardCardStyle.axis)
                        .foregroundStyle(DashboardCardStyle.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            VStack(spacing: 4) {
                ForEach(0..<((entry.leadingEmptyDays + entry.days.count + 6) / 7), id: \.self) { week in
                    HStack(spacing: 4) {
                        ForEach(0..<7) { weekday in
                            let index = week * 7 + weekday - entry.leadingEmptyDays
                            if entry.days.indices.contains(index) {
                                tile(entry.days[index])
                            } else {
                                Color.clear.accessibilityHidden(true)
                            }
                        }
                    }
                }
            }
        }
        // Sunday stays on the left even in right-to-left locales.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func tile(_ day: LedgerEntry.Day) -> some View {
        DashboardDateTile(date: day.date, hasRecorded: !day.expenses.isEmpty, hasUpcoming: !day.upcoming.isEmpty,
                          style: .month(amount: day.amount.tileAmount(code: entry.code)), isSelected: false,
                          minHeight: 0, verticalPadding: 0, fillsHeight: true)
            .accessibilityValue(day.amount.currencyString(code: entry.code))
    }
}

struct ExpenseCalendarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SageExpenseCalendarWidget", provider: SpendingTimeline(preview: LedgerEntry.preview, load: LedgerEntry.load)) { entry in
            WidgetEntryContainer(entry: entry) { ExpenseCalendarEntryView(entry: entry) }
        }
        .configurationDisplayName("Expense Calendar")
        .description("See what you spent each day this month.")
        .supportedFamilies([.systemLarge])
    }
}

#Preview(as: .systemLarge) { ExpenseCalendarWidget() } timeline: { LedgerEntry.preview }
