import SwiftUI

struct WeekPage: View {
    let snapshot: WatchSnapshot
    let now: Date
    @State private var selectedDate: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var days: [WatchDaySnapshot] { snapshot.week ?? [] }

    private var selected: WatchDaySnapshot? {
        let day = selectedDate ?? (snapshot.isInWeek(now) ? now : snapshot.generatedAt)
        return days.first { snapshot.reportingCalendar.isDate($0.date, inSameDayAs: day) } ?? days.last
    }

    var body: some View {
        ScrollView {
            if let selected {
                VStack(spacing: 6) {
                    strip(selected: selected)
                    HStack {
                        Text(snapshot.dayLabel(selected.date, now: now))
                        Spacer(minLength: 4)
                        Text(snapshot.currency(selected.amount))
                            .monospacedDigit()
                            .foregroundStyle(.tint)
                            .privacySensitive()
                    }
                    .font(WatchStyle.row)
                    .foregroundStyle(WatchStyle.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 6)
                    .accessibilityElement(children: .combine)

                    ForEach(selected.expenses) { expense in
                        WatchExpenseRow(expense: expense, amount: snapshot.currency(expense.amount),
                                        detail: expense.isUpcoming ? "Upcoming" : expense.categoryName)
                    }
                    if selected.expenses.isEmpty {
                        note("No expenses")
                    } else if selected.hiddenExpenseCount > 0 {
                        note("+\(selected.hiddenExpenseCount) more on iPhone")
                    }
                }
                .padding(.horizontal, WatchStyle.pageInset)
            } else {
                note("Open Syl on iPhone to update this week.")
            }
        }
        .onChange(of: snapshot.reportingCalendar.startOfDay(for: now)) { selectedDate = nil }
        .onChange(of: days.first?.date) { selectedDate = nil }
        .watchPageTitle(title)
        .containerBackground(WatchStyle.background, for: .tabView)
    }

    private var title: String {
        guard let first = days.first, !snapshot.isInWeek(now) else { return "This Week" }
        return "From \(first.date.formatted(snapshot.dateStyle().month(.abbreviated).day()))"
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(WatchStyle.detail)
            .foregroundStyle(WatchStyle.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 44)
    }

    private func strip(selected: WatchDaySnapshot) -> some View {
        HStack(spacing: 1) {
            ForEach(days) { day in
                let isSelected = day.id == selected.id
                let isToday = snapshot.reportingCalendar.isDate(day.date, inSameDayAs: now)
                Button { selectedDate = day.date } label: {
                    VStack(spacing: 1) {
                        // Text(_:format:) would use the watch's time zone instead of the snapshot's.
                        Text(day.date.formatted(snapshot.dateStyle().weekday(.narrow)))
                            .font(WatchStyle.axis)
                            .foregroundStyle(isSelected ? WatchStyle.onSage : WatchStyle.secondary)
                        Text(day.date.formatted(snapshot.dateStyle().day()))
                            .font(WatchStyle.isCompact ? WatchStyle.detail.monospacedDigit() : WatchStyle.amount)
                            .foregroundStyle(isSelected ? WatchStyle.onSage : WatchStyle.label)
                        dot(day, color: isSelected ? WatchStyle.onSage : .accentColor)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background {
                        let tile = RoundedRectangle(cornerRadius: WatchStyle.tileRadius)
                        if isSelected {
                            tile.fill(.tint)
                        } else if isToday {
                            tile.strokeBorder(.tint, lineWidth: 1.5)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                .accessibilityLabel(day.date.formatted(snapshot.dateStyle().weekday(.wide).month(.wide).day()))
                .accessibilityValue(day.expenses.isEmpty ? "No expenses" : snapshot.currency(day.amount))
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: selected.id)
        .sensoryFeedback(.selection, trigger: selectedDate) { _, date in date != nil }
    }

    /// Filled for recorded spending, outlined when everything that day is still upcoming.
    private func dot(_ day: WatchDaySnapshot, color: Color) -> some View {
        Circle()
            .fill(day.expenses.contains { !$0.isUpcoming } ? color : .clear)
            .overlay { Circle().strokeBorder(color, lineWidth: 1) }
            .frame(width: 5, height: 5)
            .opacity(day.expenses.isEmpty ? 0 : 1)
    }
}
