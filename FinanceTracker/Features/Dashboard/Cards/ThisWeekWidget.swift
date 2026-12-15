import SwiftUI
import SageKit

struct ThisWeekWidget: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.relativeDateReference) private var referenceDate
    @Environment(\.categoryColors) private var categoryColors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var minimumDayWidth = 36.0
    @State private var selectedDate: Date?
    @Namespace private var selection

    let days: [SpendingCalendarMonth.Day]

    var body: some View {
        if let first = days.first, let last = days.last {
            let today = Calendar.current.startOfDay(for: referenceDate)
            let current = (first.date...last.date).contains(today)
            let selected = days.first { $0.date == (selectedDate ?? today) } ?? last
            Section {
                VStack(spacing: 12) {
                    DashboardCardHeader(title: current ? DashboardWidget.thisWeek.title : "Last full week",
                                        detail: Text(first.date..<last.date, format: .interval.month(.abbreviated).day()))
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
                }
                .fontDesign(.rounded)

                Divider()
                VStack(alignment: .leading, spacing: 0) {
                    // Keep the native list mounted across day changes, including empty days.
                    DashboardExpenseList(expenses: selected.expenses)
                    if selected.isEmpty {
                        Text("No expenses")
                            .font(.subheadline)
                            .foregroundStyle(DaylightBackground.secondaryLabel)
                            .frame(minHeight: 60)
                            .accessibilityIdentifier("this-week-empty")
                    }
                    ForEach(selected.upcomingExpenses) { expense in
                        ExpenseRowView(
                            name: expense.name,
                            amount: expense.amount.currencyString(code: config.ledgerCurrencyCode),
                            date: String(localized: "Upcoming"),
                            categoryName: expense.category.rawValue,
                            categoryColor: expense.category.color(in: categoryColors),
                            glyph: .symbol("calendar"),
                            isRecurring: true
                        )
                        .padding(.vertical, 6)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .onChange(of: first.date) { selectedDate = nil }
            .onChange(of: today) { selectedDate = nil }
        }
    }

    private func dayStrip(selected: Date) -> some View {
        HStack(spacing: 0) {
            ForEach(days) { day in
                DayButton(day: day, isSelected: day.date == selected, selectedDate: $selectedDate,
                          minimumDayWidth: minimumDayWidth)
                    .matchedGeometryEffect(id: day.date, in: selection)
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 16)
                .fill(.sageTint)
                .padding(.horizontal, 2)
                .matchedGeometryEffect(id: selected, in: selection, isSource: false)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: selected)
        }
        .sensoryFeedback(.selection, trigger: selectedDate) { _, newDate in newDate != nil }
    }
}

private struct DayButton: View {
    @Environment(\.self) private var environment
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
            VStack(spacing: 4) {
                Text(day.date, format: .dateTime.weekday(.narrow))
                    .font(.caption2.weight(.medium))
                    .opacity(isSelected ? 1 : 0.7)
                Text(number, format: .number)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                Circle().frame(width: 4, height: 4).opacity(day.isEmpty ? 0 : 1)
            }
            .foregroundStyle(isSelected ? Color.sageTint.legibleForeground(in: environment) : .primary)
            .contentTransition(.opacity)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: isSelected)
            .padding(.vertical, 6)
            .frame(minWidth: minimumDayWidth, maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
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
