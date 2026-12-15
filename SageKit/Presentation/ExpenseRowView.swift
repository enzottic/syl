import SwiftUI

public struct ExpenseRowIcon: View {
    private let glyph: TagGlyph?
    private let color: Color

    public init(glyph: TagGlyph?, color: Color) {
        self.glyph = glyph
        self.color = color
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(color.opacity(0.18))
                .frame(width: 40, height: 40)
            if let glyph {
                TagGlyphView(glyph)
                    .foregroundStyle(color)
            }
        }
    }
}

/// The expense row from Syl's lists, shared with Siri's result cards.
public struct ExpenseRowView: View {
    @Environment(\.self) private var environment

    let name: String
    let amount: String
    let date: String
    let categoryName: String?
    let categoryColor: Color
    let glyph: TagGlyph?
    let tagColor: Color?
    let extraTagCount: Int
    let isRecurring: Bool

    public init(
        name: String,
        amount: String,
        date: String,
        categoryName: String? = nil,
        categoryColor: Color,
        glyph: TagGlyph?,
        tagColor: Color? = nil,
        extraTagCount: Int = 0,
        isRecurring: Bool
    ) {
        self.name = name
        self.amount = amount
        self.date = date
        self.categoryName = categoryName
        self.categoryColor = categoryColor
        self.glyph = glyph
        self.tagColor = tagColor
        self.extraTagCount = extraTagCount
        self.isRecurring = isRecurring
    }

    private var badgeColor: Color { tagColor ?? categoryColor }

    private var dateLine: String {
        categoryName.map { "\($0) · \(date)" } ?? date
    }

    public var body: some View {
        HStack(spacing: 12) {
            ExpenseRowIcon(glyph: glyph, color: badgeColor)
                .overlay(alignment: .bottomTrailing) {
                    if extraTagCount > 0 {
                        Text("+\(extraTagCount)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(badgeColor.legibleForeground(in: environment))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(badgeColor))
                            .offset(x: 4, y: 4)
                    }
                }

            VStack(alignment: .leading, spacing: 3) {
                Text(name)
                    .font(.body)
                    .fontWeight(.semibold)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Text(dateLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    if isRecurring {
                        Image(systemName: "arrow.trianglehead.2.clockwise")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            Text(amount)
                .font(.body)
                .fontWeight(.medium)
        }
        .padding(.vertical, 4)
    }
}
