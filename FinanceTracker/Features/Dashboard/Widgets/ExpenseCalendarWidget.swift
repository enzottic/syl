import SwiftUI
import SageKit

struct ExpenseCalendarWidget: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.relativeDateReference) private var referenceDate
    let month: SpendingCalendarMonth
    @State private var selectedDate: Date?
    @ScaledMetric(relativeTo: .caption2) private var minimumDayWidth = 36.0

    private let calendar = Calendar.current

    var body: some View {
        DashboardCardHeader(.expenseCalendar)
        ViewThatFits(in: .horizontal) {
            calendarGrid(month)
                .frame(minWidth: minimumDayWidth * 7 + 24)
            ScrollView(.horizontal) {
                calendarGrid(month)
                    .frame(minWidth: minimumDayWidth * 7 + 24)
            }
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .onChange(of: month.days.first?.date) { selectedDate = nil }
    }

    private func calendarGrid(_ month: SpendingCalendarMonth) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                ForEach(0..<7) { weekday in
                    Text(calendar.veryShortWeekdaySymbols[weekday])
                        .font(DashboardCardStyle.axis)
                        .foregroundStyle(DashboardCardStyle.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(calendar.weekdaySymbols[weekday])
                }
            }
            .padding(.bottom, 2)

            ForEach(0..<((month.leadingEmptyDays + month.days.count + 6) / 7), id: \.self) { week in
                HStack(spacing: 4) {
                    ForEach(0..<7) { weekday in
                        let index = week * 7 + weekday - month.leadingEmptyDays
                        if month.days.indices.contains(index) {
                            dayCell(month.days[index])
                        } else {
                            Color.clear
                                .frame(maxWidth: .infinity)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
        }
        // Sunday stays on the left even in right-to-left locales.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func dayCell(_ day: SpendingCalendarMonth.Day) -> some View {
        let isToday = calendar.isDate(day.date, inSameDayAs: referenceDate)
        let isSelected = selectedDate == day.date
        let isFuture = day.date > calendar.startOfDay(for: referenceDate)
        let dayNumber = calendar.component(.day, from: day.date)

        return Button {
            selectedDate = day.date
        } label: {
            DashboardDateTile(day: day, style: .month(amount: day.amount.tileAmount(code: config.ledgerCurrencyCode)), isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityLabel(day.date.formatted(date: .complete, time: .omitted))
        .accessibilityValue(dayAccessibilityValue(day, isFuture: isFuture, isToday: isToday))
        .accessibilityHint("Show expenses for this day")
        .accessibilityIdentifier("expense-calendar-day-\(dayNumber)")
        .popover(isPresented: Binding(
            get: { selectedDate == day.date },
            set: { if !$0 { selectedDate = nil } }
        )) {
            DailySpendingDetails(day: day)
                .padding(.vertical, 16)
                .padding(.horizontal, 18)
                .frame(idealWidth: 280, maxWidth: 320)
                .fixedSize(horizontal: false, vertical: true)
                .presentationCompactAdaptation(.popover)
                .presentationBackground(.cardBackground)
                .presentationCornerRadius(DashboardCardStyle.cornerRadius)
        }
    }

    private func dayAccessibilityValue(_ day: SpendingCalendarMonth.Day, isFuture: Bool, isToday: Bool) -> String {
        if isFuture {
            let recorded = day.amount - day.upcomingAmount
            return recorded == 0
                ? "\(day.upcomingAmount.currencyString(code: config.ledgerCurrencyCode)) upcoming"
                : "\(recorded.currencyString(code: config.ledgerCurrencyCode)) recorded, \(day.upcomingAmount.currencyString(code: config.ledgerCurrencyCode)) upcoming"
        }
        return "\(day.amount.currencyString(code: config.ledgerCurrencyCode)) spent\(isToday ? ", Today" : "")"
    }
}

extension Double {
    /// Short enough for a calendar tile, such as "$1.7K".
    func tileAmount(code: String) -> String {
        let rounded = rounded(.up)
        if abs(rounded) >= 1_000 {
            return rounded.formatted(
                .currency(code: code)
                    .notation(.compactName)
                    .precision(.fractionLength(0...1))
            )
        }
        return rounded.formatted(.currency(code: code).precision(.fractionLength(0)))
    }
}

#Preview {
    List {
        ExpenseCalendarWidget(month: SpendingCalendarMonth(month: .now, expenses: [.example]))
    }
    .environmentInjection()
}
