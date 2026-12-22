import SwiftUI
import WidgetKit
import SageKit
import SwiftData

/// A dashboard card heading, sized for a widget.
struct WidgetHeader: View {
    let widget: DashboardWidget
    var title: LocalizedStringKey?
    var detail: Text?
    var large = false

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: widget.symbol)
                .font(large ? DashboardCardStyle.symbol : .system(size: 15, weight: .medium))
                .foregroundStyle(.sageTint)
                .widgetAccentable()
                .accessibilityHidden(true)
            Text(title ?? widget.title)
                .font(large ? DashboardCardStyle.title : .subheadline.bold())
                .minimumScaleFactor(0.8)
                .layoutPriority(1)
            Spacer(minLength: 4)
            detail
                .font(.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(DashboardCardStyle.secondary)
                .minimumScaleFactor(0.6)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct WidgetBar: View {
    let fraction: Double
    let tint: Color
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(tint)
                .frame(width: proxy.size.width * min(max(fraction, 0), 1))
        }
        .frame(height: height)
        .background(tint.opacity(0.16), in: .capsule)
        .widgetAccentable()
        .accessibilityHidden(true)
    }
}

struct WidgetExpenseRow: View {
    @Environment(\.categoryColors) private var colors
    @Environment(\.relativeDateReference) private var referenceDate
    let expense: ExpenseSnapshot
    let code: String
    var compact = false
    var showsDate = true

    var body: some View {
        let category = Text(expense.category.rawValue)
        HStack(spacing: compact ? 10 : DashboardCardStyle.spacing) {
            DashboardRowIcon(glyph: expense.glyph ?? .symbol(expense.category.symbolName),
                             color: expense.tagColor ?? expense.category.color(in: colors), compact: compact)
                .widgetAccentable()
            VStack(alignment: .leading, spacing: compact ? 0 : 2) {
                Text(expense.name).font(DashboardCardStyle.row)
                (showsDate ? Text("\(category) · \(expense.date.dayLabel(relativeTo: referenceDate))") : category)
                    .font(compact ? .caption2.weight(.medium) : DashboardCardStyle.detail)
                    .foregroundStyle(DashboardCardStyle.secondary)
            }
            Spacer(minLength: 4)
            Text(expense.amount.currencyString(code: code))
                .font(DashboardCardStyle.amount)
                .layoutPriority(1)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

/// Shows as many whole rows as fit, so larger text drops a row instead of clipping one.
struct WidgetExpenseRows: View {
    let expenses: [ExpenseSnapshot]
    let code: String
    var compact = false
    var showsDate = true

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach((1...max(expenses.count, 1)).reversed(), id: \.self) { count in
                VStack(spacing: 0) {
                    ForEach(expenses.prefix(count)) { expense in
                        WidgetExpenseRow(expense: expense, code: code, compact: compact, showsDate: showsDate)
                            .frame(minHeight: compact ? 32 : 44, maxHeight: DashboardCardStyle.rowHeight)
                    }
                }
            }
        }
    }
}

struct WidgetMessage: View {
    let text: LocalizedStringKey

    var body: some View {
        Text(text)
            .font(DashboardCardStyle.detail)
            .foregroundStyle(DashboardCardStyle.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension ExpenseSnapshot {
    init(_ expense: Expense, colorSource: ExpenseColorSource) {
        let tag = expense.tags?.first { !$0.isDeleted }
        self.init(id: expense.id, name: expense.name, amount: expense.amount, category: expense.category,
                  date: expense.date, glyph: tag?.glyph, tagColor: colorSource == .tag ? tag?.color : nil)
    }

    init(_ rule: RecurringExpenseRule, date: Date, colorSource: ExpenseColorSource) {
        let tags = (rule.tags?.isEmpty == false ? rule.tags : rule.tag.map { [$0] }) ?? []
        let tag = tags.first { !$0.isDeleted }
        // A rule can recur within one week, so its own ID isn't unique per row.
        self.init(id: UUID(), name: rule.name, amount: rule.amount, category: rule.category,
                  date: date, glyph: tag?.glyph, tagColor: colorSource == .tag ? tag?.color : nil)
    }
}
