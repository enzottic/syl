import SwiftUI
import WidgetKit
import SageKit

struct DailyChartEntry: TimelineEntry {
    let date: Date
    let total: Double
    let days: [SpendingMonthSummary.Point]
    let averageDays: [SpendingMonthSummary.Point]
    let historicalMonthCount: Int
    let hasExpenses: Bool
    let currencyCode: String?
    var isUnavailable = false

    var daysInMonth: Int { Calendar.current.range(of: .day, in: .month, for: date)?.count ?? 31 }

    static func unavailable(at date: Date) -> DailyChartEntry {
        DailyChartEntry(date: date, total: 0, days: [], averageDays: [], historicalMonthCount: 0,
                        hasExpenses: false, currencyCode: LedgerCurrency.currentCode, isUnavailable: true)
    }

    static var preview: DailyChartEntry {
        let calendar = Calendar.current
        let date = calendar.date(bySetting: .day, value: 18, of: .now) ?? .now
        let daysInMonth = calendar.range(of: .day, in: .month, for: date)?.count ?? 31
        let days = (1...18).map { day in
            SpendingMonthSummary.Point(day: day, total: 240 + Double(day / 3) * 155 + Double(day) * 24)
        }
        return DailyChartEntry(date: date, total: days.last?.total ?? 0, days: days,
                               averageDays: (1...daysInMonth).map { .init(day: $0, total: Double($0) * 105) },
                               historicalMonthCount: 6, hasExpenses: true, currencyCode: "USD")
    }

    @MainActor
    static func load(at date: Date) -> Self {
        if ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
            return .preview
        }
        let calendar = Calendar.current
        guard let store = ExpenseStore.shared,
              let monthStart = calendar.dateInterval(of: .month, for: date)?.start,
              let historyStart = calendar.date(byAdding: .month, value: -6, to: monthStart) else {
            return .unavailable(at: date)
        }
        do {
            let expenses = try store.fetchExpenses(from: historyStart, to: date)
            let summary = SpendingMonthSummary(month: date, expenses: expenses,
                                               firstRecordedDate: try store.earliestExpenseDate(),
                                               now: date, calendar: calendar)
            return DailyChartEntry(date: date, total: summary.total, days: summary.days,
                                   averageDays: summary.averageDays, historicalMonthCount: summary.historicalMonthCount,
                                   hasExpenses: !summary.expenses.isEmpty, currencyCode: LedgerCurrency.currentCode)
        } catch {
            return .unavailable(at: date)
        }
    }
}

struct DailyChartEntryView: View {
    let entry: DailyChartEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(entry.date, format: .dateTime.month(.wide).year())
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)

            if entry.isUnavailable {
                ContentUnavailableView("Spending unavailable", systemImage: "exclamationmark.triangle",
                                       description: Text("Open Syl to reload your data."))
            } else if let currencyCode = entry.currencyCode {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(entry.total, format: .currency(code: currencyCode))
                        .font(.largeTitle.bold())
                        .minimumScaleFactor(0.65)
                    Text("spent")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)

                DailySpendingChart(series: [.init(category: nil, points: entry.days, color: .sage)],
                                   averageDays: entry.averageDays, daysInMonth: entry.daysInMonth,
                                   currencyCode: currencyCode)
                    .frame(maxHeight: .infinity)

                HStack(spacing: 12) {
                    HStack(spacing: 4) {
                        Capsule().fill(.sage).frame(width: 12, height: 3).accessibilityHidden(true)
                        Text("This month")
                    }
                    if entry.historicalMonthCount > 0 {
                        HStack(spacing: 4) {
                            HStack(spacing: 2) {
                                Capsule().frame(width: 5, height: 2)
                                Capsule().frame(width: 5, height: 2)
                            }
                            .accessibilityHidden(true)
                            Text("\(entry.historicalMonthCount)-month average")
                        }
                        .foregroundStyle(.secondary)
                    }
                }
                .font(.caption2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

                if !entry.hasExpenses {
                    Text("No expenses this month. Add one in Syl.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } else {
                ContentUnavailableView("Confirm your currency", systemImage: "dollarsign.circle",
                                       description: Text("Open Syl to confirm your ledger currency."))
            }
        }
        .fontDesign(.rounded)
    }
}

struct DailyChartWidget: Widget {
    let kind = "SageDailyChartWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SpendingTimeline(preview: DailyChartEntry.preview, load: DailyChartEntry.load)) { entry in
            DailyChartEntryView(entry: entry)
                .privacySensitive()
                .containerBackground(.sageBackground, for: .widget)
        }
        .configurationDisplayName("Monthly Spending Overview")
        .description("Follow this month's cumulative spending against your recent monthly average.")
        .supportedFamilies([.systemLarge])
    }
}

#Preview("Monthly Spending Overview", as: .systemLarge) {
    DailyChartWidget()
} timeline: {
    DailyChartEntry.preview
}
