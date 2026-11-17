//
//  RecentExpenseRow.swift
//  FinanceTrackerWidgetExtension
//

import SwiftUI
import WidgetKit
import SageKit

struct RecentExpenseRow<Entry: WidgetCurrencyEntry>: View {
    @Environment(\.categoryColors) private var categoryColors

    let expense: ExpenseSnapshot
    let entry: Entry

    var body: some View {
        let tint = expense.tagColor ?? expense.category.color(in: categoryColors)
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(0.18))
                if let glyph = expense.glyph {
                    TagGlyphView(glyph)
                        .font(.system(size: 14))
                        .foregroundStyle(tint)
                } else {
                    Text(expense.category.rawValue.prefix(1))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(tint)
                }
            }
            .frame(width: 30, height: 30)
            .widgetAccentable()
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(expense.name)
                    .font(.subheadline)
                Text("\(expense.category.rawValue) · \(expense.date.relative(to: entry.date))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .layoutPriority(-1)

            Spacer(minLength: 8)

            Text(entry.currencyString(expense.amount))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(expense.name), \(entry.currencyString(expense.amount)), \(expense.category.rawValue), \(expense.date.formatted(date: .abbreviated, time: .omitted))")
    }
}
