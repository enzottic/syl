import SwiftUI
import SwiftData
import SageKit

struct ExpenseCalendarWidget: View {
    @Environment(AppConfiguration.self) private var config
    private let selectedMonth: Date
    @Query private var expenses: [Expense]
    @Query private var existingRecurringExpenses: [Expense]
    @Query private var recurringRules: [RecurringExpenseRule]
    @State private var selectedDate: Date?
    @ScaledMetric(relativeTo: .caption2) private var minimumDayWidth = 40.0

    private let calendar = Calendar.current

    init(selectedMonth: Date) {
        self.selectedMonth = selectedMonth
        _expenses = expenseQuery(for: selectedMonth)
        _existingRecurringExpenses = Query(ExpenseFetchDescriptors.recurringScheduled(in: selectedMonth))
    }

    var body: some View {
        let month = SpendingCalendarMonth(month: selectedMonth, expenses: expenses, recurringRules: recurringRules,
                                          existingRecurringExpenses: existingRecurringExpenses, calendar: calendar)
        let levels = HeatLevels(days: month.days, today: calendar.startOfDay(for: .now))

        VStack(spacing: 12) {
            ViewThatFits(in: .horizontal) {
                calendarGrid(month, levels: levels)
                    .frame(minWidth: minimumDayWidth * 7 + 24)
                ScrollView(.horizontal) {
                    calendarGrid(month, levels: levels)
                        .frame(minWidth: minimumDayWidth * 7 + 24)
                }
            }
            legend
        }
        .onChange(of: selectedMonth) { selectedDate = nil }
    }

    private var legend: some View {
        HStack(spacing: 4) {
            Text("Less")
            ForEach(0..<HeatLevels.count, id: \.self) { level in
                RoundedRectangle(cornerRadius: 3)
                    .fill(HeatLevels.fill(for: level))
                    .frame(width: 11, height: 11)
            }
            Text("More")
            Spacer()
            RoundedRectangle(cornerRadius: 3)
                .strokeBorder(Color(.separator), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                .frame(width: 11, height: 11)
            Text("Upcoming")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }

    private func calendarGrid(_ month: SpendingCalendarMonth, levels: HeatLevels) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(0..<7) { weekday in
                    Text(calendar.shortWeekdaySymbols[weekday].uppercased())
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(calendar.weekdaySymbols[weekday])
                }
            }
            .padding(.bottom, 4)

            ForEach(0..<((month.leadingEmptyDays + month.days.count + 6) / 7), id: \.self) { week in
                HStack(spacing: 4) {
                    ForEach(0..<7) { weekday in
                        let index = week * 7 + weekday - month.leadingEmptyDays
                        if month.days.indices.contains(index) {
                            dayCell(month.days[index], level: levels.level(for: month.days[index]))
                        } else {
                            Color.clear
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
        }
        // Keep the requested Sunday-to-Saturday column order in every locale.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func dayCell(_ day: SpendingCalendarMonth.Day, level: Int?) -> some View {
        let isToday = calendar.isDateInToday(day.date)
        let isFuture = day.date > calendar.startOfDay(for: .now)
        let dayNumber = calendar.component(.day, from: day.date)

        return Button {
            selectedDate = day.date
        } label: {
            VStack(spacing: 2) {
                Text(dayNumber.formatted())
                    .font(.caption)
                    .fontWeight(isToday ? .bold : .medium)
                    .foregroundStyle(.primary)
                Text(day.amount > 0 ? calendarAmount(day.amount) : " ")
                    .font(.caption2)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .monospacedDigit()
            .padding(.horizontal, 2)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background {
                if let level {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(HeatLevels.fill(for: level))
                }
            }
            .overlay {
                if isToday {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.sageTint, lineWidth: 1.5)
                } else if !day.upcomingExpenses.isEmpty {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color(.separator), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(day.date.formatted(date: .complete, time: .omitted))
        .accessibilityValue(dayAccessibilityValue(day, isFuture: isFuture, isToday: isToday))
        .accessibilityHint("Show expenses for this day")
        .accessibilityIdentifier("expense-calendar-day-\(dayNumber)")
        .popover(isPresented: Binding(
            get: { selectedDate == day.date },
            set: { if !$0 { selectedDate = nil } }
        )) {
            dayDetails(day, isFuture: isFuture)
                .presentationCompactAdaptation(.popover)
                .presentationBackground(.regularMaterial)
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

    private func dayDetails(_ day: SpendingCalendarMonth.Day, isFuture: Bool) -> some View {
        DailySpendingDetails(date: day.date, total: day.amount, expenses: day.expenses,
                             upcomingExpenses: day.upcomingExpenses, isFuture: isFuture,
                             accessibilityPrefix: "expense-calendar-day")
        .padding(16)
        .frame(idealWidth: 280, maxWidth: 320)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func calendarAmount(_ amount: Double) -> String {
        let rounded = amount.rounded(.up)
        let code = config.ledgerCurrencyCode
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
    @Previewable @State var container: ModelContainer = {
        let container = try! SageModelContainer.make(for: .previewEmpty)
        let monthStart = Calendar.current.dateInterval(of: .month, for: .now)!.start
        container.mainContext.insert(Expense(name: "Rent", amount: 1400, category: .needs, date: monthStart))
        container.mainContext.insert(Expense(name: "Groceries", amount: 88.75, category: .needs))
        try! container.mainContext.save()
        return container
    }()

    ExpenseCalendarWidget(selectedMonth: .now)
        .dashboardCard()
        .padding()
        .environmentInjection(container: container)
}

/// Buckets recorded spending by quartile among the month's spending days, so
/// a single large bill like rent doesn't wash out every other day.
private struct HeatLevels {
    static let count = 5

    private let thresholds: [Double]
    private let today: Date

    init(days: [SpendingCalendarMonth.Day], today: Date) {
        self.today = today
        let amounts = days
            .filter { $0.date <= today }
            .map { $0.amount - $0.upcomingAmount }
            .filter { $0 > 0 }
            .sorted()
        thresholds = amounts.isEmpty ? [] : (1..<4).map { amounts[(amounts.count * $0) / 4] }
    }

    /// `nil` for future days, which stay unfilled.
    func level(for day: SpendingCalendarMonth.Day) -> Int? {
        guard day.date <= today else { return nil }
        let amount = day.amount - day.upcomingAmount
        guard amount > 0 else { return 0 }
        return 1 + thresholds.filter { amount >= $0 }.count
    }

    static func fill(for level: Int) -> Color {
        level == 0 ? Color(.tertiarySystemFill).opacity(0.6) : Color.sage.opacity(0.1 + 0.1 * Double(level))
    }
}
