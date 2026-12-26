import SageKit
import SwiftUI

struct ExpenseCategoryTiles: View {
    @Environment(\.categoryColors) private var categoryColors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var category: ExpenseCategory
    var onInteraction: () -> Void = {}

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                buttons
            }

            VStack(spacing: 10) {
                buttons
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: category)
    }

    private var buttons: some View {
        ForEach(ExpenseCategory.allCases, id: \.self) { category in
            let selected = self.category == category
            let color = category.color(in: categoryColors)
            Button {
                onInteraction()
                self.category = category
            } label: {
                tile(category, color: color, selected: selected)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("expense-category-\(category.rawValue.lowercased())")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityValue(selected ? "Selected" : "Not selected")
        }
    }

    private func tile(_ category: ExpenseCategory, color: Color, selected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18)
        return VStack(spacing: 4) {
            DashboardRowIcon(glyph: .symbol(category.symbolName), color: color)
            Text(category.rawValue)
                .font(DashboardCardStyle.row)
                .foregroundStyle(DashboardCardStyle.label)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .frame(minWidth: 84, maxWidth: .infinity, minHeight: 76)
        .background(selected ? Color.cardBackground.mix(with: color, by: 0.14) : .cardBackground, in: shape)
        .overlay { if selected { shape.strokeBorder(color, lineWidth: 1.5) } }
        .overlay(alignment: .topTrailing) {
            if selected { SelectionMark(color: color).padding(8) }
        }
        .contentShape(shape)
    }
}

private struct SelectionMark: View {
    @Environment(\.self) private var environment
    let color: Color

    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(color.legibleForeground(in: environment))
            .frame(width: 16, height: 16)
            .background(color, in: .circle)
            .accessibilityHidden(true)
    }
}
