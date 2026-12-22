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
        Color(uiColor: .adaptive(light: light, dark: dark, increasedContrast: .label))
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

struct DashboardRowIcon: View {
    @Environment(\.self) private var environment
    let glyph: TagGlyph
    let color: Color
    var extraTagCount = 0
    var prominent = false
    var compact = false

    var body: some View {
        let dark = environment.colorScheme == .dark
        let size: CGFloat = prominent ? 44 : compact ? 28 : DashboardCardStyle.tileSize
        let radius: CGFloat = prominent ? 14 : compact ? 9 : DashboardCardStyle.tileRadius
        let symbol = prominent ? Font.system(size: 21, weight: .medium)
            : compact ? .system(size: 14, weight: .medium) : DashboardCardStyle.symbol
        TagGlyphView(glyph)
            .font(symbol)
            .foregroundStyle(color.mix(with: dark ? .white : .black, by: dark ? 0.35 : 0.23))
            .frame(width: size, height: size)
            .background(color.opacity(0.15), in: .rect(cornerRadius: radius))
            .overlay(alignment: .bottomTrailing) {
                if extraTagCount > 0 {
                    Text("+\(extraTagCount)")
                        .font(DashboardCardStyle.axis)
                        .foregroundStyle(color.legibleForeground(in: environment))
                        .padding(.horizontal, 4)
                        .background(color, in: .capsule)
                        .offset(x: 4, y: 4)
                }
            }
            .accessibilityHidden(true)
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
    let date: Date
    let hasRecorded: Bool
    let hasUpcoming: Bool
    let style: Style
    let isSelected: Bool
    var minHeight: CGFloat = 58
    var verticalPadding: CGFloat = 6
    var fillsHeight = false

    private var isEmpty: Bool { !hasRecorded && !hasUpcoming }

    var body: some View {
        let today = environment.calendar.isDate(date, inSameDayAs: environment.relativeDateReference)
        let foreground = Color.sageTint.legibleForeground(in: environment)
        let primary = isSelected ? foreground : DashboardCardStyle.label
        let secondary = isSelected ? foreground : DashboardCardStyle.secondary
        let tile = RoundedRectangle(cornerRadius: DashboardCardStyle.tileRadius)
        let number = Text(date, format: .dateTime.day()).font(DashboardCardStyle.amount)
        VStack(spacing: 2) {
            switch style {
            case .week:
                Text(date, format: .dateTime.weekday(.narrow))
                    .font(DashboardCardStyle.axis)
                    .foregroundStyle(secondary)
                number
                let dot = isSelected ? foreground : Color.sageTint
                Circle()
                    .fill(hasRecorded ? dot : .clear)
                    .overlay { Circle().strokeBorder(dot, lineWidth: 1.25) }
                    .frame(width: 5, height: 5)
                    .padding(.top, 2)
                    .opacity(isEmpty ? 0 : 1)
            case .month(let amount):
                number.foregroundStyle(isEmpty ? secondary : primary)
                Text(amount)
                    .font(DashboardCardStyle.axis)
                    .foregroundStyle(secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .opacity(isEmpty ? 0 : 1)
            case .detail:
                Text(date, format: .dateTime.month(.abbreviated))
                    .font(DashboardCardStyle.axis)
                number
            }
        }
        .foregroundStyle(primary)
        .padding(.horizontal, 2)
        .padding(.vertical, verticalPadding)
        .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: fillsHeight ? .infinity : nil)
        .background {
            switch style {
            case .week:
                // The strip animates one shared selection behind its days.
                if today && !isSelected { tile.strokeBorder(.sageTint, lineWidth: 1.5) }
            case .month:
                if isSelected {
                    tile.fill(.sageTint)
                } else if hasUpcoming {
                    tile.strokeBorder(.sageTint, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                } else {
                    if !isEmpty { tile.fill(.sageTint.opacity(0.08)) }
                    if today { tile.strokeBorder(.sageTint, lineWidth: 1.5) }
                }
            case .detail:
                tile.fill(.sageTint)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
    }
}

extension DashboardDateTile {
    init(day: SpendingCalendarMonth.Day, style: Style, isSelected: Bool) {
        self.init(date: day.date, hasRecorded: !day.expenses.isEmpty, hasUpcoming: !day.upcomingExpenses.isEmpty,
                  style: style, isSelected: isSelected)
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
