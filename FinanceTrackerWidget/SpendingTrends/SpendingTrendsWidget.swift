import AppIntents
import Charts
import SwiftUI
import WidgetKit
import SageKit

struct SpendingTrendsEntry: WidgetCurrencyEntry {
    let date: Date
    let timeframe: SpendingTrends.Timeframe
    let periods: [SpendingTrends.Period]
    var currencyCode: String? = LedgerCurrency.currentCode
    var isUnavailable: Bool { periods.isEmpty }

    @MainActor
    static func load(at date: Date, timeframe: SpendingTrends.Timeframe) -> Self {
        guard let store = ExpenseStore.shared, let trends = trends(at: date, timeframe: timeframe),
              let expenses = try? store.fetchExpenses(from: trends.window.start, to: trends.window.end) else {
            return Self(date: date, timeframe: timeframe, periods: [])
        }
        return Self(date: date, timeframe: timeframe, periods: trends.periods(in: expenses, now: date))
    }

    static func preview(_ timeframe: SpendingTrends.Timeframe) -> Self {
        let totals = timeframe == .months ? [4120, 3890, 4415, 3760, 4280, 3562.23] : [745.20, 610.35, 2207.27, 638.61, 388.73, 367.62]
        let periods = trends(at: .now, timeframe: timeframe)?.periods(in: []) ?? []
        return Self(date: .now, timeframe: timeframe, periods: zip(periods, totals).map { period, total in
            .init(start: period.start, lastDay: period.lastDay, total: total, isInProgress: period.isInProgress)
        }, currencyCode: "USD")
    }

    private static func trends(at date: Date, timeframe: SpendingTrends.Timeframe) -> SpendingTrends? {
        Calendar.current.dateInterval(of: .month, for: date)
            .map { SpendingTrends(month: $0, timeframe: timeframe, referenceDate: date) }
    }
}

struct SpendingTrendsProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SpendingTrendsEntry { .preview(.months) }

    func snapshot(for configuration: SpendingTrendsAppIntent, in context: Context) async -> SpendingTrendsEntry {
        let timeframe = timeframe(configuration)
        return context.isPreview ? .preview(timeframe) : await .load(at: .now, timeframe: timeframe)
    }

    func timeline(for configuration: SpendingTrendsAppIntent, in context: Context) async -> Timeline<SpendingTrendsEntry> {
        let entry = await SpendingTrendsEntry.load(at: .now, timeframe: timeframe(configuration))
        return Timeline(entries: [entry], policy: WidgetRefreshPolicy.standard(after: entry.date))
    }

    private func timeframe(_ configuration: SpendingTrendsAppIntent) -> SpendingTrends.Timeframe {
        configuration.period == .weeks ? .weeks : .months
    }
}

struct SpendingTrendsEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SpendingTrendsEntry

    var body: some View {
        let large = family == .systemLarge
        VStack(alignment: .leading, spacing: large ? 12 : 8) {
            WidgetHeader(widget: .spendingTrends, detail: entry.timeframe == .months ? Text("Months") : Text("Weeks"), large: large)
            if let latest = entry.periods.last {
                let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                                   : AnyLayout(HStackLayout(alignment: .bottom, spacing: 12))
                layout {
                    summary(latest, large: large)
                    TrendsBarChart(entry: entry, latest: latest, showsAmounts: large)
                }
            }
        }
    }

    private func summary(_ period: SpendingTrends.Period, large: Bool) -> some View {
        let layout = large ? AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                           : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        return layout {
            Text(period.total.currencyStringRounded(code: entry.code))
                .font(large ? DashboardCardStyle.total : .title2.bold().monospacedDigit())
                .minimumScaleFactor(0.5)
            if large { Spacer(minLength: 8) }
            Text((period.start..<period.lastDay).formatted(.interval.month(.abbreviated).day()))
                .font(large ? DashboardCardStyle.detail : .caption.weight(.medium))
                .foregroundStyle(DashboardCardStyle.secondary)
                .minimumScaleFactor(0.7)
        }
        .lineLimit(1)
        .frame(width: large ? nil : 88, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct TrendsBarChart: View {
    @Environment(\.self) private var environment
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: SpendingTrendsEntry
    let latest: SpendingTrends.Period
    let showsAmounts: Bool

    var body: some View {
        // Tinted and clear widgets keep only opacity, so solid fills would hide the label on top.
        let flattened = renderingMode != .fullColor
        // Six week dates don't fit side by side in the medium widget, so label every other one.
        let sparse = entry.timeframe == .weeks && !showsAmounts
        let labels = entry.periods.reversed().enumerated().filter { !sparse || $0.offset.isMultiple(of: 2) }.map { label($0.element) }
        Chart(entry.periods) { period in
            BarMark(x: .value("Period", label(period)), y: .value("Spent", period.total), width: .ratio(0.55))
                .foregroundStyle(Color.sageTint.opacity(period.id == latest.id ? 1 : 0.35))
                .clipShape(TrendBar(striped: period.isInProgress))
        }
        .chartXAxis {
            AxisMarks { value in
                AxisValueLabel(verticalSpacing: 6) {
                    if let text = value.as(String.self), labels.contains(text) {
                        let active = text == label(latest)
                        Text(text)
                            .font(DashboardCardStyle.axis)
                            .foregroundStyle(!active ? DashboardCardStyle.secondary : flattened ? DashboardCardStyle.label
                                             : Color.sageTint.legibleForeground(in: environment))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 3)
                            .frame(minWidth: 30, minHeight: 20)
                            .background(active ? Color.sageTint.opacity(flattened ? 0.3 : 1) : .clear, in: .capsule)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                if showsAmounts, let amount = value.as(Double.self), amount != 0 {
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                    AxisValueLabel {
                        Text(amount, format: .currency(code: entry.code).notation(.compactName).precision(.fractionLength(0...1)))
                            .font(DashboardCardStyle.axis)
                            .foregroundStyle(DashboardCardStyle.secondary)
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func label(_ period: SpendingTrends.Period) -> String {
        entry.timeframe == .months ? period.start.formatted(.dateTime.month(.abbreviated))
            : period.start.formatted(.dateTime.month(.defaultDigits).day())
    }
}

/// Keeps the kind of the former Monthly Spending Overview so placed widgets update in place.
struct SpendingTrendsWidget: Widget {
    let kind = "SageDailyChartWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: SpendingTrendsAppIntent.self, provider: SpendingTrendsProvider()) { entry in
            WidgetEntryContainer(entry: entry) {
                SpendingTrendsEntryView(entry: entry)
            }
        }
        .configurationDisplayName("Spending Trends")
        .description("Compare your spending across recent months or weeks.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

#Preview("Medium", as: .systemMedium) {
    SpendingTrendsWidget()
} timeline: {
    SpendingTrendsEntry.preview(.months)
    SpendingTrendsEntry.preview(.weeks)
}

#Preview("Large", as: .systemLarge) {
    SpendingTrendsWidget()
} timeline: {
    SpendingTrendsEntry.preview(.months)
    SpendingTrendsEntry.preview(.weeks)
}
