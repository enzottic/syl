import SwiftUI
import SageKit

struct TopSpendingBreakdown: View {
    @Environment(AppConfiguration.self) private var config
    let rows: [TagSpending]
    let accentColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(rows) { row in
                rowView(row)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rowView(_ row: TagSpending) -> some View {
        HStack(spacing: 8) {
            if let glyph = row.glyph {
                TagGlyphView(glyph)
                    .foregroundStyle(row.tintColor ?? accentColor)
                    .frame(width: 24, alignment: .center)
            } else {
                Circle()
                    .fill(accentColor)
                    .frame(width: 10, height: 10)
                    .frame(width: 24, alignment: .center)
            }

            Text(row.label)
                .font(.subheadline)
                .lineLimit(1)

            Spacer(minLength: 8)

            Text(row.amount.currencyString(code: config.ledgerCurrencyCode))
                .font(.subheadline)
                .fontWeight(.medium)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.label)
        .accessibilityValue(row.amount.currencyString(code: config.ledgerCurrencyCode))
    }
}
