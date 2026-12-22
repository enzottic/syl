import Charts
import SwiftUI

struct WatchSpendingChart: View {
    let snapshot: WatchSnapshot
    let now: Date
    @ScaledMetric(relativeTo: .title) private var amountSize = 28.0

    var body: some View {
        let days = snapshot.recentDays
        let dayLabels = days.map(dayLabel)
        let total = days.reduce(0) { $0 + $1.amount }
        let todayLabel = days.last.flatMap {
            snapshot.reportingCalendar.isDate($0.date, inSameDayAs: now) ? dayLabel($0) : nil
        }
        VStack(alignment: .leading, spacing: 0) {
            Text(total, format: .currency(code: snapshot.currencyCode))
                .font(.system(size: amountSize, weight: .bold, design: .rounded))
                .monospacedDigit().minimumScaleFactor(0.5)
                .privacySensitive()
            if let first = days.first, let last = days.last {
                Text("\(dateLabel(first.date)) – \(dateLabel(last.date))")
                    .font(WatchStyle.detail).foregroundStyle(WatchStyle.secondary)
                Chart {
                    RuleMark(y: .value("Average", total / Double(days.count)))
                        .foregroundStyle(WatchStyle.secondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .accessibilityHidden(true)
                    ForEach(days) { day in
                        BarMark(x: .value("Day", dayLabel(day)), y: .value("Net spending", day.amount))
                            .foregroundStyle(barColor(day, isToday: dayLabel(day) == todayLabel))
                            .cornerRadius(4)
                            .accessibilityLabel(dateLabel(day.date))
                            .accessibilityValue(day.amount.formatted(.currency(code: snapshot.currencyCode)))
                    }
                }
                .chartYScale(domain: .automatic(includesZero: true))
                .chartXScale(domain: dayLabels)
                .chartXAxis {
                    AxisMarks(values: dayLabels) { value in
                        AxisValueLabel {
                            if let label = value.as(String.self) {
                                Text(label).font(WatchStyle.axis)
                                    .foregroundStyle(label == todayLabel ? Color.accentColor : WatchStyle.secondary)
                            }
                        }
                    }
                }
                .chartYAxis(.hidden)
                .frame(maxHeight: .infinity)
                .padding(.top, 6)
                .privacySensitive()
                HStack(alignment: .firstTextBaseline) {
                    Text("\(todayLabel == nil ? dateLabel(last.date) : "Today") \(Text(last.amount, format: .currency(code: snapshot.currencyCode)).fontWeight(.semibold))")
                    Spacer(minLength: 4)
                    Text("avg \((total / Double(days.count)).formatted(.currency(code: snapshot.currencyCode).precision(.fractionLength(0))))")
                        .foregroundStyle(WatchStyle.secondary)
                }
                .font(WatchStyle.detail)
                .padding(.top, 4)
                .privacySensitive()
            } else {
                Text("Open Syl on iPhone to update daily spending.")
                    .font(WatchStyle.detail).foregroundStyle(WatchStyle.secondary)
                    .lineLimit(3)
                    .frame(maxHeight: .infinity)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.65)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(WatchStyle.label)
        .padding(.horizontal, 6)
        .watchPageTitle(days.count == 7 ? "Last 7 Days" : "Recent Days")
        .containerBackground(WatchStyle.background, for: .tabView)
    }

    private func barColor(_ day: WatchDailySpending, isToday: Bool) -> Color {
        if isToday { return .accentColor }
        return day.amount < 0 ? WatchStyle.secondary.opacity(0.4) : .accentColor.opacity(0.4)
    }

    private func dayLabel(_ day: WatchDailySpending) -> String {
        String(snapshot.reportingCalendar.component(.day, from: day.date))
    }

    private func dateLabel(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(calendar: snapshot.reportingCalendar, timeZone: snapshot.reportingCalendar.timeZone)
            .month(.abbreviated).day())
    }
}

#Preview { WatchSpendingChart(snapshot: .preview, now: WatchSnapshot.preview.generatedAt) }
