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
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    heading
                    controls
                }
                VStack(alignment: .leading, spacing: 4) {
                    heading
                    controls
                }
            }
            SpendingTrendsChart(trends: trends, category: selectedCategory, tagID: activeTag?.id)
        }
        .fontDesign(.rounded)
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
        return DashboardCardHeader(title: DashboardWidget.spendingTrends.title)
            .opacity(filters == nil ? 1 : 0)
            .accessibilityHidden(filters != nil)
            .overlay(alignment: .leading) {
                if let filters {
                    Button {
                        selectedTag = nil
                        selectedCategory = nil
                    } label: {
                        HStack(spacing: 6) {
                            filters.lineLimit(1).truncationMode(.middle)
                            Image(systemName: "xmark")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .fixedSize()
                        }
                        .font(.subheadline.weight(.semibold))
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
                .font(.title3)
        }
        .tint(.sageTint)
        .padding(.trailing, -10)
        .padding(.vertical, -6)
    }

    private var timeframeMenu: some View {
        Menu {
            Picker("Timeframe", selection: $timeframe) {
                Text("Months").tag(SpendingTrends.Timeframe.months)
                Text("Weeks").tag(SpendingTrends.Timeframe.weeks)
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 5) {
                Text(timeframe == .months ? "Months" : "Weeks")
                Image(systemName: "chevron.down").imageScale(.small)
            }
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(.sageTint.opacity(0.1), in: .capsule)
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
        let selected = periods.first { axisLabel($0) == selectedBar } ?? periods.last!
        let tint = category?.color(in: colors) ?? .sageTint
        let code = config.ledgerCurrencyCode
        summary(selected)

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
                            .font(.caption2.weight(active ? .bold : .medium))
                            .foregroundStyle(active ? tint.legibleForeground(in: environment) : DaylightBackground.secondaryLabel)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .padding(.horizontal, 3)
                            .frame(minWidth: 36, minHeight: 23)
                            .background(active ? tint : .clear, in: .capsule)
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
                            .font(.caption2)
                    }
                }
            }
        }
        .frame(height: 150)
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

    private func summary(_ period: SpendingTrends.Period) -> some View {
        let amount = Text(period.total.budgetCurrencyString(code: config.ledgerCurrencyCode))
            .font(.title.bold())
            .monospacedDigit()
            .contentTransition(.numericText(value: period.total))
            .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: period.total)
        let date = Text(periodLabel(period))
            .font(.footnote.weight(.semibold))
            .foregroundStyle(DaylightBackground.secondaryLabel)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                amount
                Spacer(minLength: 8)
                date
            }
            VStack(alignment: .leading, spacing: 4) {
                amount.lineLimit(1).minimumScaleFactor(0.5)
                date
            }
        }
        .accessibilityElement(children: .combine)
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
