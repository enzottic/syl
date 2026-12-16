import Charts
import SageKit
import SwiftData
import SwiftUI

struct SpendingTrendsWidget: View {
    @Environment(\.relativeDateReference) private var referenceDate
    @State private var timeframe: SpendingTrends.Timeframe = .months
    @State private var selectedCategory: ExpenseCategory?
    @State private var selectedTag: ExpenseTag?
    let month: DateInterval

    private var activeTag: ExpenseTag? {
        guard let selectedTag, !selectedTag.isDeleted else { return nil }
        return selectedTag
    }

    var body: some View {
        let trends = SpendingTrends(month: month, timeframe: timeframe, referenceDate: referenceDate)
        DashboardPair {
            heading
        } trailing: {
            controls
        }
        SpendingTrendsChart(trends: trends, category: selectedCategory, tagID: activeTag?.id)
    }

    private var filterTitle: Text? {
        switch (activeTag, selectedCategory) {
        case let (tag?, category?): Text("\(tag.name) · \(category.rawValue)")
        case let (tag?, nil): Text(tag.name)
        case let (nil, category?): Text(category.rawValue)
        case (nil, nil): nil
        }
    }

    private var heading: some View {
        let filters = filterTitle
        // Measure the original heading so long filters never move the controls to a second row.
        return DashboardCardHeader(.spendingTrends)
            .opacity(filters == nil ? 1 : 0)
            .accessibilityHidden(filters != nil)
            .overlay(alignment: .leading) {
                if let filters {
                    Button {
                        selectedTag = nil
                        selectedCategory = nil
                    } label: {
                        HStack(spacing: 8) {
                            DashboardWidget.spendingTrends.headerIcon
                            filters.lineLimit(1).truncationMode(.middle)
                            Image(systemName: "xmark")
                                .font(DashboardCardStyle.action)
                                .foregroundStyle(.sageTint)
                                .fixedSize()
                        }
                        .font(DashboardCardStyle.title)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear spending trends filters")
                    .accessibilityValue(filters)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("spending-trends-clear-filters")
                }
            }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            timeframeMenu
            StatsFilterMenu(selectedCategory: $selectedCategory, selectedTag: $selectedTag)
                .font(DashboardCardStyle.symbol)
                .foregroundStyle(.sageTint)
        }
        .tint(.sageTint)
        .padding(.trailing, -12)
        .padding(.vertical, -10)
    }

    private var timeframeMenu: some View {
        Menu {
            Picker("Timeframe", selection: $timeframe) {
                Text("Months").tag(SpendingTrends.Timeframe.months)
                Text("Weeks").tag(SpendingTrends.Timeframe.weeks)
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 4) {
                Text(timeframe == .months ? "Months" : "Weeks")
                Image(systemName: "chevron.down").imageScale(.small)
            }
            .font(DashboardCardStyle.action)
            .foregroundStyle(.sageTint)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .accessibilityIdentifier("spending-trends-timeframe")
    }
}

private struct SpendingTrendsChart: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.categoryColors) private var colors
    @Environment(\.self) private var environment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .caption2) private var chartHeight = 135.0
    @Query private var expenses: [Expense]
    @State private var selectedBar: String?
    let trends: SpendingTrends
    let category: ExpenseCategory?

    init(trends: SpendingTrends, category: ExpenseCategory?, tagID: UUID?) {
        self.trends = trends
        self.category = category
        _expenses = Query(StatsExpenseFetchDescriptors.window(in: trends.window, tagID: tagID))
    }

    var body: some View {
        let periods = trends.periods(in: expenses, category: category)
        let latest = periods.last!
        let selected = periods.first { axisLabel($0) == selectedBar } ?? latest
        let tint = category?.color(in: colors) ?? .sageTint
        let code = config.ledgerCurrencyCode
        summary(selected, showPeriod: trends.timeframe == .weeks || selected.id != latest.id)

        Chart(periods) { period in
            BarMark(x: .value("Period", axisLabel(period)), y: .value("Spent", period.total), width: .ratio(0.55))
                .foregroundStyle(tint.opacity(period.id == selected.id ? 1 : 0.35))
                .clipShape(TrendBar(striped: period.isInProgress))
        }
        .chartXSelection(value: $selectedBar)
        .chartGesture { proxy in
            SpatialTapGesture().onEnded { proxy.selectXValue(at: $0.location.x) }
        }
        .chartXAxis {
            AxisMarks { value in
                AxisValueLabel(verticalSpacing: 6) {
                    if let label = value.as(String.self) {
                        let active = label == axisLabel(selected)
                        Text(label)
                            .font(DashboardCardStyle.axis)
                            .foregroundStyle(active ? Color.sageTint.legibleForeground(in: environment) : DashboardCardStyle.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .padding(.horizontal, 3)
                            .frame(minWidth: 34, minHeight: 22)
                            .background(active ? Color.sageTint : .clear, in: .capsule)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                if let amount = value.as(Double.self), amount != 0 {
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                    AxisValueLabel {
                        Text(amount, format: .currency(code: code).notation(.compactName).precision(.fractionLength(0...1)))
                            .font(DashboardCardStyle.axis)
                            .foregroundStyle(DashboardCardStyle.secondary)
                    }
                }
            }
        }
        .frame(height: chartHeight)
        .accessibilityRepresentation {
            ForEach(periods) { period in
                Button(periodLabel(period)) { selectedBar = axisLabel(period) }
                    .accessibilityValue(period.total.currencyString(code: code))
                    .accessibilityAddTraits(selected.id == period.id ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("spending-trends-chart")
        .onChange(of: trends.window.start) { selectedBar = nil }
        .sensoryFeedback(.selection, trigger: selectedBar) { _, newBar in newBar != nil }
    }

    private func summary(_ period: SpendingTrends.Period, showPeriod: Bool) -> some View {
        let amount = period.total.budgetCurrencyString(code: config.ledgerCurrencyCode)
        let date = periodLabel(period)
        return DashboardPair(alignment: .firstTextBaseline) {
            Text(amount)
                .font(DashboardCardStyle.total)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText(value: period.total))
                .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: period.total)
        } trailing: {
            if showPeriod {
                Text(date)
                    .font(DashboardCardStyle.detail)
                    .foregroundStyle(DashboardCardStyle.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(amount), \(date)")
        .accessibilityIdentifier("spending-trends-total")
    }

    private func axisLabel(_ period: SpendingTrends.Period) -> String {
        switch trends.timeframe {
        case .months: period.start.formatted(.dateTime.month(.abbreviated))
        case .weeks: period.start.formatted(.dateTime.month(.defaultDigits).day())
        }
    }

    private func periodLabel(_ period: SpendingTrends.Period) -> String {
        switch trends.timeframe {
        case .months where period.isInProgress:
            (period.start..<period.lastDay).formatted(.interval.month(.abbreviated).day().year())
        case .months: period.start.formatted(.dateTime.month(.wide).year())
        case .weeks: (period.start..<period.lastDay).formatted(.interval.month(.abbreviated).day())
        }
    }
}

private struct TrendBar: Shape {
    let striped: Bool

    func path(in rect: CGRect) -> Path {
        let bar = UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 3,
                                         bottomTrailingRadius: 3, topTrailingRadius: 8).path(in: rect)
        guard striped, !rect.isEmpty else { return bar }
        var stripes = Path()
        for x in stride(from: rect.minX - rect.height, through: rect.maxX, by: 7) {
            stripes.move(to: CGPoint(x: x, y: rect.maxY))
            stripes.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
        }
        return bar.subtracting(stripes.strokedPath(StrokeStyle(lineWidth: 1.5)))
    }
}
