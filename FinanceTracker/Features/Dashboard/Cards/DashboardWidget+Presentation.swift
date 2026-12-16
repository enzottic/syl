import SwiftUI
import SageKit

enum DashboardCardStyle {
    static let cornerRadius: CGFloat = 24
}

struct DashboardDateTile: View {
    enum Style {
        case regular, today, selected
    }

    @Environment(\.self) private var environment
    let date: Date
    let style: Style

    var body: some View {
        let highlighted = style != .regular
        let selected = style == .selected
        VStack(spacing: 1) {
            (style == .today ? Text("Today") : Text(date, format: .dateTime.month(.abbreviated)))
                .font((selected ? Font.caption : .caption2).weight(.medium))
                .opacity(highlighted ? 1 : 0.68)
            Text(date, format: .dateTime.day())
                .font((selected ? Font.title3 : .body).weight(.semibold))
                .monospacedDigit()
        }
        .foregroundStyle(highlighted ? Color.sageTint.legibleForeground(in: environment) : .primary)
        .padding(.vertical, 5)
        .padding(.horizontal, 3)
        .frame(minWidth: selected ? 45 : nil, maxWidth: .infinity, minHeight: selected ? 51 : 48)
        .background(highlighted ? Color.sageTint : .clear, in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
    }
}

struct DashboardCardHeader: View {
    let title: LocalizedStringKey
    var detail: Text?

    var body: some View {
        let heading = Text(title).font(.subheadline.weight(.semibold))
        Group {
            if let detail {
                let caption = detail.font(.footnote).foregroundStyle(DaylightBackground.secondaryLabel)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        heading
                        Spacer(minLength: 8)
                        caption
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        heading
                        caption
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                heading
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .fontDesign(.rounded)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

extension DashboardWidget {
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
