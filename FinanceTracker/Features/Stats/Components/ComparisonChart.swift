import Charts
import SageKit
import SwiftUI

struct ComparisonChart: View {
    @Environment(AppConfiguration.self) private var config
    let comparison: SpendingComparison
    var compact = false

    var body: some View {
        let summary = comparison.summary
        let lastDay = max(summary.days.count, comparison.change == nil ? 0 : summary.previousDays.count, 2)
        Chart {
            if comparison.change != nil {
                line(summary.previousDays, month: comparison.previousMonth, previous: true)
            }
            line(summary.days, month: comparison.month, previous: false)
        }
        .chartXScale(domain: 1...lastDay)
        .chartXAxis {
            if !compact {
                AxisMarks(values: [1] + [5, 10, 15, 20, 25, 30].filter { $0 < lastDay - 1 } + [lastDay]) {
                    AxisValueLabel()
                }
            }
        }
        .chartYAxis {
            if !compact {
                AxisMarks(values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(amount.currencyStringRounded(code: config.ledgerCurrencyCode)).font(.caption2)
                        }
                    }
                }
            }
        }
        .accessibilityHidden(compact)
    }

    @ChartContentBuilder
    private func line(_ points: [SpendingMonthSummary.Point], month: Date, previous: Bool) -> some ChartContent {
        let name = month.formatted(.dateTime.month(.wide))
        let color = previous ? Color.secondary : .sageTint
        ForEach(points) { point in
            LineMark(x: .value("Day", point.day), y: .value("Spent", point.total),
                     series: .value("Month", name))
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: previous ? 1.5 : 2.5, dash: previous ? [4, 3] : []))
                .accessibilityLabel("\(name), day \(point.day)")
                .accessibilityValue(point.total.currencyString(code: config.ledgerCurrencyCode))
        }
        if let last = points.last {
            PointMark(x: .value("Day", last.day), y: .value("Spent", last.total))
                .symbolSize(compact ? 16 : 30)
                .foregroundStyle(color)
                .accessibilityHidden(true)
        }
    }
}
