import SageKit
import SwiftUI

struct SpendingChanges: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.categoryColors) private var categoryColors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var minimumRowWidth = 300.0
    @State private var byCategory = false
    @State private var showsAllTags = false
    @State private var expandedRow: SpendingComparison.Row.ID?
    let comparison: SpendingComparison

    var body: some View {
        let rows = byCategory ? comparison.categories : comparison.tags
        let hasPrevious = comparison.change != nil
        let collapsedRows = byCategory ? rows[...] : rows.prefix(3)
        let showsToggle = collapsedRows.count < rows.count
        let showsTagNote = !byCategory && (comparison.summary.expenses + comparison.summary.previousExpenses)
            .contains(where: { ($0.tags?.count ?? 0) > 1 })
        let maximum = abs(rows.first?.change ?? 0)

        Picker("Breakdown", selection: $byCategory) {
            Text("By tag").tag(false)
            Text("By category").tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .onChange(of: byCategory) { expandedRow = nil }

        VStack(alignment: .leading, spacing: 0) {
            if rows.isEmpty {
                Text("No expenses").foregroundStyle(.secondary)
            } else if hasPrevious {
                Text(maximum == 0 ? "Same as \(comparison.previousPeriod)" : "vs. \(comparison.previousPeriod)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 6)
            }
            ForEach(showsAllTags ? rows[...] : collapsedRows) { row in
                if hasPrevious {
                    changeRow(row, maximum: maximum)
                } else {
                    nameAndAmount(row, amount: Text(row.current.budgetCurrencyString(code: config.ledgerCurrencyCode)))
                        .frame(minHeight: 52)
                        .accessibilityElement(children: .combine)
                }
            }
            if showsToggle {
                Divider().padding(.top, 6)
                tagToggle
            }
            if showsTagNote {
                Text("Expenses with multiple tags count in each tag.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .padding(.top, showsToggle ? 0 : 12)
            }
        }
        .monospacedDigit()
        .padding(showsToggle && !showsTagNote ? [] : .bottom)
    }

    @ViewBuilder
    private func changeRow(_ row: SpendingComparison.Row, maximum: Double) -> some View {
        let expanded = expandedRow == row.id
        let value = row.change.budgetCurrencyString(code: config.ledgerCurrencyCode)
        let amount = row.change > 0 ? Text("+\(value)") : Text(value)
        Button {
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.22)) {
                expandedRow = expanded ? nil : row.id
            }
        } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    name(row).frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 8) {
                        changeBar(row.change, maximum: maximum).frame(minWidth: 68).frame(height: 52)
                        amount.fixedSize()
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(minWidth: minimumRowWidth)
                VStack(spacing: 6) {
                    nameAndAmount(row, amount: amount)
                    changeBar(row.change, maximum: maximum).frame(height: 18)
                }
                .padding(.vertical, 6)
            }
            .font(.subheadline.weight(.semibold))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(row.label)
        .accessibilityValue(amount)
        .accessibilityHint(expanded ? "Hide monthly amounts" : "Show monthly amounts")

        if expanded {
            monthlyAmounts(row)
        }
    }

    private func name(_ row: SpendingComparison.Row) -> some View {
        HStack(spacing: 8) {
            Group {
                switch row.source {
                case .tag(let tag):
                    ExpenseRowIcon(glyph: tag.glyph ?? .symbol("tag.slash"), color: tag.tintColor ?? .secondary)
                case .category(let category):
                    ExpenseRowIcon(glyph: .symbol(category.symbolName), color: category.color(in: categoryColors))
                }
            }
            .font(.body)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityHidden(true)
            Text(row.label)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.leading)
        }
    }

    private func nameAndAmount(_ row: SpendingComparison.Row, amount: Text) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                name(row)
                Spacer()
                amount
            }
            VStack(alignment: .leading, spacing: 4) {
                name(row)
                amount
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline.weight(.semibold))
    }

    private func changeBar(_ change: Double, maximum: Double) -> some View {
        GeometryReader { geometry in
            let half = geometry.size.width / 2
            ZStack {
                Rectangle().fill(.secondary.opacity(0.3)).frame(width: 1)
                if change != 0 && maximum > 0 {
                    let width = min(half, max(2, half * abs(change) / maximum))
                    UnevenRoundedRectangle(bottomTrailingRadius: 5, topTrailingRadius: 5)
                        .fill(change > 0 ? Color.orange : .sage)
                        .frame(width: width, height: 10)
                        .scaleEffect(x: change > 0 ? 1 : -1, y: 1)
                        .offset(x: change > 0 ? width / 2 : -width / 2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func monthlyAmounts(_ row: SpendingComparison.Row) -> some View {
        let code = config.ledgerCurrencyCode
        let previous = Text("\(comparison.previousMonth, format: .dateTime.month(.abbreviated)) \(row.previous.budgetCurrencyString(code: code))")
        let current = Text("\(comparison.month, format: .dateTime.month(.abbreviated)) \(row.current.budgetCurrencyString(code: code))")
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                previous
                Image(systemName: "arrow.forward").foregroundStyle(.secondary).accessibilityHidden(true)
                current
            }
            VStack(alignment: .leading, spacing: 4) {
                previous
                current
            }
        }
        .font(.footnote.weight(.medium))
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(.sage.opacity(0.12), in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("spending-change-amounts")
    }

    private var tagToggle: some View {
        Button {
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.22)) {
                showsAllTags.toggle()
                expandedRow = nil
            }
        } label: {
            HStack(spacing: 5) {
                Text(showsAllTags ? "Show less" : "Show all")
                Image(systemName: showsAllTags ? "chevron.up" : "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .font(.footnote.weight(.semibold))
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("spending-tags-toggle")
    }
}
