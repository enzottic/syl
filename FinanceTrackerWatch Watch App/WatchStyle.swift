import SwiftUI
import UIKit
import WatchKit

/// The dashboard's dark palette and card styling, sized for the wrist.
enum WatchStyle {
    /// 40 and 41 mm watches.
    static let isCompact = WKInterfaceDevice.current().screenBounds.width < 180

    /// Keeps content clear of the page dots and scroll bar.
    static let pageInset: CGFloat = 8
    static let cornerRadius: CGFloat = 18
    static let tileSize: CGFloat = 30
    static let tileRadius: CGFloat = 10

    static let title = Font.system(.headline, design: .rounded, weight: .bold)
    static let row = Font.system(.body, design: .rounded, weight: .semibold)
    static let amount = row.monospacedDigit()
    static let detail = Font.system(.footnote, design: .rounded, weight: .semibold)
    static let axis = Font.system(.caption2, design: .rounded, weight: .semibold).monospacedDigit()

    static let background = Color(red: 19/255, green: 25/255, blue: 22/255)
    static let card = Color(red: 32/255, green: 41/255, blue: 35/255)
    static let label = Color(red: 245/255, green: 248/255, blue: 243/255)
    static let secondary = Color(red: 178/255, green: 189/255, blue: 179/255)
    static let warning = Color(red: 255/255, green: 147/255, blue: 138/255)
    static let onSage = Color(red: 26/255, green: 43/255, blue: 18/255)
}

struct WatchSky: View {
    var tint = Color.accentColor
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let base = WatchStyle.background
        let warmth = Color(red: 1, green: 0.78, blue: 0.58)
        let sunlight = Color(red: 1, green: 0.91, blue: 0.62)
        if reduceTransparency {
            base
        } else {
            MeshGradient(
                width: 3, height: 3,
                points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.5], [0.5, 0.5], [1, 0.5],
                    [0, 1], [0.5, 1], [1, 1]
                ],
                colors: [
                    base, base.mix(with: tint, by: 0.06), base.mix(with: tint, by: 0.2),
                    base.mix(with: sunlight, by: 0.05), base.mix(with: sunlight, by: 0.08), base.mix(with: tint, by: 0.1),
                    base.mix(with: warmth, by: 0.14), base.mix(with: sunlight, by: 0.08), base
                ]
            )
        }
    }
}

extension WatchCategorySnapshot {
    var isSavings: Bool { categoryName == "Savings" }

    var symbolName: String {
        switch categoryName {
        case "Needs": "house"
        case "Wants": "heart"
        case "Savings": "leaf"
        default: "circle"
        }
    }

    var status: BudgetStatus {
        BudgetStatus(spent: totalSpent, budget: monthlyBudget, goal: isSavings ? .target : .limit)
    }

    var tint: Color { status.isOverBudget ? WatchStyle.warning : color.color }
}

extension WatchSnapshot {
    func currency(_ amount: Double, rounded: Bool = false) -> String {
        let format = FloatingPointFormatStyle<Double>.Currency(code: currencyCode)
        return amount.formatted(rounded ? format.precision(.fractionLength(0)) : format)
    }

    func dateStyle() -> Date.FormatStyle {
        Date.FormatStyle(calendar: reportingCalendar, timeZone: reportingCalendar.timeZone)
    }

    func dayLabel(_ date: Date, now: Date) -> String {
        let calendar = reportingCalendar
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day
        return switch days {
        case -1: "Yesterday"
        case 0: "Today"
        case 1: "Tomorrow"
        default: date.formatted(dateStyle().weekday(.abbreviated).month(.abbreviated).day())
        }
    }
}

struct WatchExpenseRow: View {
    let expense: WatchExpenseSnapshot
    let amount: String
    let detail: String

    var body: some View {
        HStack(spacing: 8) {
            glyph
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(expense.color.color.mix(with: .white, by: 0.35))
                .frame(width: WatchStyle.tileSize, height: WatchStyle.tileSize)
                .background(expense.color.color.opacity(0.18), in: .rect(cornerRadius: WatchStyle.tileRadius))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        Text(expense.name).fixedSize()
                        Spacer(minLength: 0)
                        Text(amount).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(expense.name)
                        Text(amount)
                    }
                }
                .font(WatchStyle.amount)
                Text(detail)
                    .font(WatchStyle.detail)
                    .foregroundStyle(WatchStyle.secondary)
            }
            .lineLimit(1)
        }
        .foregroundStyle(WatchStyle.label)
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WatchStyle.card, in: .rect(cornerRadius: WatchStyle.cornerRadius))
        .privacySensitive()
        .accessibilityElement(children: .combine)
    }

    // The phone's newer OS can offer symbols this watch doesn't have.
    @ViewBuilder
    private var glyph: some View {
        if let symbol = expense.symbolName, UIImage(systemName: symbol) != nil {
            Image(systemName: symbol)
        } else if let emoji = expense.emoji {
            Text(emoji)
        } else {
            Image(systemName: "tag")
        }
    }
}
