import SwiftUI
import SageKit

struct ThisWeekWidget: View {
    @Environment(\.relativeDateReference) private var referenceDate
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var minimumDayWidth = 36.0
    @State private var selectedDate: Date?
    @Namespace private var selection

    let days: [SpendingCalendarMonth.Day]

    var body: some View {
        if let first = days.first, let last = days.last {
            let today = Calendar.current.startOfDay(for: referenceDate)
            let selected = days.first { $0.date == (selectedDate ?? today) } ?? last
            VStack(alignment: .leading, spacing: DashboardCardStyle.spacing) {
                DashboardCardHeader(.thisWeek)
                ViewThatFits(in: .horizontal) {
                    dayStrip(selected: selected.date)
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal) {
                            dayStrip(selected: selected.date)
                        }
                        .onChange(of: selected.date, initial: true) {
                            proxy.scrollTo(selected.date, anchor: .center)
                        }
                    }
                }

                Divider()
                VStack(alignment: .leading, spacing: 0) {
                    // Keep the native list mounted across day changes, including empty days.
                    DashboardExpenseList(expenses: selected.expenses)
                    if selected.isEmpty {
                        Text("No expenses")
                            .font(DashboardCardStyle.detail)
                            .foregroundStyle(DashboardCardStyle.secondary)
                            .frame(maxWidth: .infinity, minHeight: DashboardCardStyle.rowHeight)
                            .accessibilityIdentifier("this-week-empty")
                    }
                    ForEach(selected.upcomingExpenses) { expense in
                        DashboardBillRow(rule: expense.rule, date: expense.date, showsDueDate: false)
                    }
                }
            }
            .onChange(of: first.date) { selectedDate = nil }
            .onChange(of: today) { selectedDate = nil }
        }
    }

    private func dayStrip(selected: Date) -> some View {
        HStack(spacing: 4) {
            ForEach(days) { day in
                DayButton(day: day, isSelected: day.date == selected, selectedDate: $selectedDate,
                          minimumDayWidth: minimumDayWidth)
                    .matchedGeometryEffect(id: day.date, in: selection)
            }
        }
        .background {
            RoundedRectangle(cornerRadius: DashboardCardStyle.tileRadius)
                .fill(.sageTint)
                .matchedGeometryEffect(id: selected, in: selection, isSource: false)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: selected)
        }
        .sensoryFeedback(.selection, trigger: selectedDate) { _, newDate in newDate != nil }
    }
}

private struct DayButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppConfiguration.self) private var config
    let day: SpendingCalendarMonth.Day
    let isSelected: Bool
    @Binding var selectedDate: Date?
    let minimumDayWidth: CGFloat

    var body: some View {
        let number = Calendar.current.component(.day, from: day.date)
        Button {
            selectedDate = day.date
        } label: {
            DashboardDateTile(day: day, style: .week, isSelected: isSelected)
                .contentTransition(.opacity)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: isSelected)
                .frame(minWidth: minimumDayWidth, maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(day.date, format: .dateTime.weekday(.wide).month(.wide).day().year()))
        .accessibilityValue(day.isEmpty ? Text("No expenses") :
            Text(day.amount, format: .currency(code: config.ledgerCurrencyCode)))
        .accessibilityHint("Show expenses for this day")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("this-week-day-\(number)")
    }
}

#Preview {
    DashboardView().environmentInjection()
}
