import SageKit
import SwiftData
import SwiftUI

struct DashboardRow<Content: View>: View {
    let glyph: TagGlyph
    let color: Color
    var extraTagCount = 0
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: DashboardCardStyle.spacing) {
            DashboardRowIcon(glyph: glyph, color: color, extraTagCount: extraTagCount)
            content
        }
        .foregroundStyle(DashboardCardStyle.label)
        .multilineTextAlignment(.leading)
        .padding(.vertical, 6)
        .frame(minHeight: DashboardCardStyle.rowHeight)
    }
}

struct DashboardValueRow: View {
    @Environment(AppConfiguration.self) private var config
    let name: String
    let amount: Double
    let glyph: TagGlyph
    let color: Color
    var detail: Text?
    var amountDetail: Text?
    var extraTagCount = 0

    var body: some View {
        DashboardRow(glyph: glyph, color: color, extraTagCount: extraTagCount) {
            DashboardPair {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(DashboardCardStyle.row)
                    if let detail {
                        detail.font(DashboardCardStyle.detail)
                            .foregroundStyle(DashboardCardStyle.secondary)
                    }
                }
            } trailing: {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(amount.currencyString(code: config.ledgerCurrencyCode))
                        .font(DashboardCardStyle.amount)
                    if let amountDetail {
                        amountDetail.font(DashboardCardStyle.detail)
                            .foregroundStyle(DashboardCardStyle.secondary)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct DashboardExpenseRow: View {
    enum Timing {
        case recorded(Date, recurring: Bool)
        case due(Date, ends: Bool)
        case upcoming
    }

    @Environment(AppConfiguration.self) private var config
    @Environment(\.categoryColors) private var colors
    @Environment(\.calendar) private var calendar
    @Environment(\.relativeDateReference) private var referenceDate
    let name: String
    let amount: Double
    let category: ExpenseCategory
    let tags: [ExpenseTag]
    let timing: Timing
    var amountDetail: Text?

    var body: some View {
        let activeTags = tags.filter { !$0.isDeleted }
        let tag = activeTags.first
        let tagColor = config.expenseColorSource == .tag ? tag?.color : nil
        DashboardValueRow(
            name: name, amount: amount,
            glyph: tag?.glyph ?? .symbol(category.symbolName),
            color: tagColor ?? category.color(in: colors),
            detail: Text("\(category.rawValue) · \(dateLabel)"),
            amountDetail: amountDetail,
            extraTagCount: max(0, activeTags.count - 1)
        )
    }

    private var dateLabel: Text {
        switch timing {
        case .recorded(let date, let recurring):
            let label = date.dayLabel(relativeTo: referenceDate, calendar: calendar)
            return recurring ? Text("\(label) \(Image(systemName: "arrow.trianglehead.2.clockwise"))") : label
        case .due(let date, let ends):
            if calendar.isDate(date, inSameDayAs: referenceDate) {
                return (ends ? Text("Ends today") : Text("Today")).foregroundStyle(.sageTint).bold()
            }
            if ends { return Text("Ends \(date, format: .dateTime.month(.abbreviated).day())") }
            return date.dayLabel(relativeTo: referenceDate, calendar: calendar)
        case .upcoming:
            return Text("Upcoming")
        }
    }
}
