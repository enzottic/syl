import SwiftUI
import WidgetKit
import SageKit

struct ThisWeekEntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: LedgerEntry

    var body: some View {
        let large = family == .systemLarge
        let total = entry.week.reduce(0) { $0 + $1.spent }
        VStack(spacing: 0) {
            WidgetHeader(widget: .thisWeek, detail: Text(total.currencyString(code: entry.code)), large: large)
            if large {
                strip(minHeight: 58).padding(.vertical, 10)
                Divider()
                largeDetails
                    .padding(.top, 4)
                    .frame(maxHeight: .infinity, alignment: .top)
            } else {
                Spacer(minLength: 0)
                strip(minHeight: 50)
                Spacer(minLength: 0)
                summary
            }
        }
    }

    private func strip(minHeight: CGFloat) -> some View {
        HStack(spacing: 4) {
            ForEach(entry.week) { day in
                let isToday = day.id == entry.today?.id
                // Tinted and clear widgets keep only opacity, so a solid tile would hide its date.
                DashboardDateTile(date: day.date, hasRecorded: !day.expenses.isEmpty, hasUpcoming: !day.upcoming.isEmpty,
                                  style: .week, isSelected: isToday, minHeight: minHeight)
                    .background(isToday ? Color.sageTint.opacity(renderingMode == .fullColor ? 1 : 0.3) : .clear,
                                in: .rect(cornerRadius: DashboardCardStyle.tileRadius))
                    .accessibilityValue(day.amount.currencyString(code: entry.code))
            }
        }
    }

    private var summary: some View {
        let expenses = entry.today?.expenses ?? []
        return HStack {
            VStack(alignment: .leading, spacing: 0) {
                Text("Today").font(DashboardCardStyle.row)
                Text(expenses.isEmpty ? String(localized: "No expenses") : expenses.map(\.name).joined(separator: ", "))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(DashboardCardStyle.secondary)
            }
            Spacer(minLength: 8)
            Text((entry.today?.spent ?? 0).currencyString(code: entry.code))
                .font(.headline.bold().monospacedDigit())
                .layoutPriority(1)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var largeDetails: some View {
        if entry.week.allSatisfy({ $0.expenses.isEmpty && $0.upcoming.isEmpty }) {
            WidgetMessage(text: "No expenses this week")
        } else {
            ViewThatFits(in: .vertical) {
                ForEach((1...4).reversed(), id: \.self) { WeekSections(entry: entry, rowLimit: $0) }
            }
        }
    }
}

/// Today's expenses and what's coming up. Earlier days fill the space on a quiet day.
private struct WeekSections: View {
    let entry: LedgerEntry
    let rowLimit: Int

    var body: some View {
        let today = entry.today?.expenses ?? []
        let earlier = entry.week.filter { $0.date < (entry.today?.date ?? entry.date) }
            .flatMap(\.expenses).sorted { $0.date > $1.date }
        let upcoming = entry.week.flatMap(\.upcoming)
        let hasRecorded = !today.isEmpty || !earlier.isEmpty
        let upcomingRows = upcoming.prefix(hasRecorded ? rowLimit / 2 : rowLimit)
        let todayRows = today.prefix(rowLimit - upcomingRows.count)
        // Alongside today's rows, a third section would crowd out the expenses themselves.
        let showsEarlier = today.isEmpty || upcomingRows.isEmpty
        let earlierRows = earlier.prefix(showsEarlier ? rowLimit - upcomingRows.count - todayRows.count : 0)

        VStack(alignment: .leading, spacing: 0) {
            rows(todayRows, showsDate: false)
            section("Earlier this week", earlierRows)
            section("Coming up", upcomingRows)
        }
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, _ expenses: ArraySlice<ExpenseSnapshot>) -> some View {
        if !expenses.isEmpty {
            Text(title)
                .font(DashboardCardStyle.action)
                .foregroundStyle(DashboardCardStyle.secondary)
                .lineLimit(1)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            rows(expenses, showsDate: true)
        }
    }

    private func rows(_ expenses: ArraySlice<ExpenseSnapshot>, showsDate: Bool) -> some View {
        ForEach(expenses) { expense in
            WidgetExpenseRow(expense: expense, code: entry.code, showsDate: showsDate)
                .frame(minHeight: 42, maxHeight: DashboardCardStyle.rowHeight)
        }
    }
}

struct ThisWeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SageThisWeekWidget", provider: SpendingTimeline(preview: LedgerEntry.preview, load: LedgerEntry.load)) { entry in
            WidgetEntryContainer(entry: entry) { ThisWeekEntryView(entry: entry) }
        }
        .configurationDisplayName("This Week")
        .description("See this week's spending day by day.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

#Preview("Medium", as: .systemMedium) { ThisWeekWidget() } timeline: { LedgerEntry.preview }
#Preview("Large", as: .systemLarge) { ThisWeekWidget() } timeline: {
    LedgerEntry.preview
    LedgerEntry.quietDayPreview
    LedgerEntry.emptyWeekPreview
}
