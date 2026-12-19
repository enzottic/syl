import SwiftUI
import SageKit

enum DashboardCardStyle {
    static let columnSpace = "dashboard-columns"
    static let cornerRadius: CGFloat = 24
    static let inset: CGFloat = 16
    static let spacing: CGFloat = 12
    static let rowHeight: CGFloat = 52
    static let tileSize: CGFloat = 36
    static let tileRadius: CGFloat = 11

    static let total = Font.title.bold().monospacedDigit()
    static let title = Font.headline.bold()
    static let row = Font.subheadline.weight(.semibold)
    static let amount = row.monospacedDigit()
    static let detail = Font.footnote.weight(.medium)
    static let action = Font.footnote.weight(.semibold)
    static let axis = Font.caption2.weight(.semibold).monospacedDigit()
    static let symbol = Font.system(size: 18, weight: .medium)

    static let label = adaptive(
        light: UIColor(red: 27/255, green: 35/255, blue: 29/255, alpha: 1),
        dark: UIColor(red: 245/255, green: 248/255, blue: 243/255, alpha: 1)
    )
    static let secondary = adaptive(
        light: UIColor(red: 98/255, green: 107/255, blue: 98/255, alpha: 1),
        dark: UIColor(red: 178/255, green: 189/255, blue: 179/255, alpha: 1)
    )
    static let warning = adaptive(
        light: UIColor(red: 181/255, green: 54/255, blue: 48/255, alpha: 1),
        dark: UIColor(red: 255/255, green: 147/255, blue: 138/255, alpha: 1)
    )

    private static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            if traits.accessibilityContrast == .high { return .label }
            return traits.userInterfaceStyle == .dark ? dark : light
        })
    }
}

struct DashboardPair<Leading: View, Trailing: View>: View {
    var alignment: VerticalAlignment = .center
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: alignment, spacing: 0) {
                leading
                Spacer(minLength: 8)
                trailing
            }
            VStack(alignment: .leading, spacing: 4) {
                leading
                trailing
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct DashboardCardHeader: View {
    let widget: DashboardWidget
    var detail: Text?

    init(_ widget: DashboardWidget, detail: Text? = nil) {
        self.widget = widget
        self.detail = detail
    }

    var body: some View {
        let heading = HStack(spacing: 8) {
            widget.headerIcon
            Text(widget.title)
                .font(DashboardCardStyle.title)
        }
        Group {
            if let detail {
                DashboardPair {
                    heading
                } trailing: {
                    detail.font(DashboardCardStyle.detail)
                        .foregroundStyle(DashboardCardStyle.secondary)
                }
            } else {
                heading
            }
        }
        .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct DashboardHeaderButton: View {
    let title: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(DashboardCardStyle.action)
                .foregroundStyle(.sageTint)
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.vertical, -10)
    }
}

struct DashboardDateTile: View {
    enum Style {
        case week
        case month(amount: String)
        case detail
    }

    @Environment(\.self) private var environment
    let day: SpendingCalendarMonth.Day
    let style: Style
    let isSelected: Bool

    var body: some View {
        let today = environment.calendar.isDate(day.date, inSameDayAs: environment.relativeDateReference)
        let foreground = Color.sageTint.legibleForeground(in: environment)
        let primary = isSelected ? foreground : DashboardCardStyle.label
        let secondary = isSelected ? foreground : DashboardCardStyle.secondary
        let tile = RoundedRectangle(cornerRadius: DashboardCardStyle.tileRadius)
        let number = Text(day.date, format: .dateTime.day()).font(DashboardCardStyle.amount)
        VStack(spacing: 2) {
            switch style {
            case .week:
                Text(day.date, format: .dateTime.weekday(.narrow))
                    .font(DashboardCardStyle.axis)
                    .foregroundStyle(secondary)
                number
                let dot = isSelected ? foreground : Color.sageTint
                Circle()
                    .fill(day.expenses.isEmpty ? .clear : dot)
                    .overlay { Circle().strokeBorder(dot, lineWidth: 1.25) }
                    .frame(width: 5, height: 5)
                    .padding(.top, 2)
                    .opacity(day.isEmpty ? 0 : 1)
            case .month(let amount):
                number.foregroundStyle(day.isEmpty ? secondary : primary)
                Text(amount)
                    .font(DashboardCardStyle.axis)
                    .foregroundStyle(secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .opacity(day.isEmpty ? 0 : 1)
            case .detail:
                Text(day.date, format: .dateTime.month(.abbreviated))
                    .font(DashboardCardStyle.axis)
                number
            }
        }
        .foregroundStyle(primary)
        .padding(.horizontal, 2)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 58)
        .background {
            switch style {
            case .week:
                // The strip animates one shared selection behind its days.
                if today && !isSelected { tile.strokeBorder(.sageTint, lineWidth: 1.5) }
            case .month:
                if isSelected {
                    tile.fill(.sageTint)
                } else if !day.upcomingExpenses.isEmpty {
                    tile.strokeBorder(.sageTint, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                } else {
                    if !day.isEmpty { tile.fill(.sageTint.opacity(0.08)) }
                    if today { tile.strokeBorder(.sageTint, lineWidth: 1.5) }
                }
            case .detail:
                tile.fill(.sageTint)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.date.formatted(date: .complete, time: .omitted))
    }
}

extension DashboardWidget {
    var headerIcon: some View {
        Image(systemName: symbol)
            .font(DashboardCardStyle.symbol)
            .foregroundStyle(.sageTint)
            .frame(width: 20)
            .accessibilityHidden(true)
    }

    var title: LocalizedStringKey {
        switch self {
        case .categories: "Budget"
        case .thisWeek: "This Week"
        case .expenseCalendar: "Expense Calendar"
        case .mostSpentTags: "Top Tags"
        case .upcomingRecurring: "Upcoming Expenses"
        case .recentExpenses: "Recent Expenses"
        case .spendingTrends: "Spending Trends"
        }
    }

    var symbol: String {
        switch self {
        case .categories: "chart.bar"
        case .thisWeek: "calendar.day.timeline.left"
        case .expenseCalendar: "calendar"
        case .mostSpentTags: "tag"
        case .upcomingRecurring: "arrow.trianglehead.2.clockwise.rotate.90"
        case .recentExpenses: "list.bullet.rectangle"
        case .spendingTrends: "chart.bar.xaxis"
        }
    }
}
