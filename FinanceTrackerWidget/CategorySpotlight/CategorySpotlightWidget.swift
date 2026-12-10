import SwiftUI
import WidgetKit
import SageKit

struct CategorySpotlightEntryView: View {
    @Environment(\.categoryColors) private var categoryColors
    let entry: CategorySpotlightEntry

    private var status: BudgetStatus { entry.status }
    private var isSavings: Bool { entry.category.budgetGoal == .target }
    private var color: Color { entry.category.color(in: categoryColors) }
    private var currencyCode: String {
        entry.currencyCode ?? LedgerCurrency.currentCode ?? "USD"
    }
    private var wholeCurrency: FloatingPointFormatStyle<Double>.Currency {
        .currency(code: currencyCode).precision(.fractionLength(0))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(entry.category.rawValue)
                .font(.headline)
            
            Spacer(minLength: 6)
            
            VStack(alignment: .leading, spacing: 1) {
                Text(isSavings ? "Saved" : "Spent")
                    .font(.caption2).foregroundStyle(.secondary)
                Text(entry.currencyString(entry.spent))
                    .font(.title2.bold())
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .widgetAccentable()
                if entry.budget > 0 {
                    Text(isSavings ? "of \(entry.budget.formatted(wholeCurrency)) target"
                                   : "of \(entry.budget.formatted(wholeCurrency))")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 6)
            if entry.budget > 0 {
                CategorySpotlightBar(fraction: entry.utilization, pace: isSavings ? nil : entry.monthProgress, color: color)
                    .padding(.bottom, 8)
            }
            remainingText
                .font(.caption.weight(.semibold))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.category.rawValue)
        .accessibilityValue("\(entry.currencyString(entry.spent)) spent, budget \(entry.currencyString(entry.budget)), \(entry.description(of: status))")
        .widgetAccentable(true)
    }

    private var remainingText: some View {
        let style: Color = switch status {
        case .underBudget, .targetReached: .green
        case .overBudget: .red
        case .noBudget, .noTarget, .belowTarget: .primary
        }
        return Text(status.compactSummary(currencyCode: currencyCode))
            .foregroundStyle(style)
    }
}

private struct CategorySpotlightBar: View {
    let fraction: Double
    let pace: Double?
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.secondary.opacity(0.22))
                Capsule()
                    .fill(color)
                    .frame(width: geometry.size.width * min(max(fraction, 0), 1))
                    .widgetAccentable()
                if let pace {
                    Capsule()
                        .fill(.primary)
                        .frame(width: 2, height: geometry.size.height + 6)
                        .offset(x: geometry.size.width * min(max(pace, 0), 1) - 1)
                }
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

struct CategorySpotlightWidget: Widget {
    let kind: String = "SageCategorySpotlightWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: CategorySpotlightAppIntent.self, provider: CategorySpotlightProvider()) { entry in
            WidgetEntryContainer(entry: entry) {
                CategorySpotlightEntryView(entry: entry)
            }
        }
        .configurationDisplayName("Category Spotlight")
        .description(Text("Track spending for a specific budget category"))
        .supportedFamilies([.systemSmall])
    }
}

#Preview(as: .systemSmall) {
    CategorySpotlightWidget()
} timeline: {
    CategorySpotlightEntry.preview(category: .needs)
    CategorySpotlightEntry(date: .now, category: .needs, spent: 86.40, budget: 0, currencyCode: "USD")
    CategorySpotlightEntry(date: .now, category: .savings, spent: 1600, budget: 1400, currencyCode: "USD")
    CategorySpotlightEntry(date: .now, category: .wants, spent: 2400, budget: 2100, currencyCode: "USD")
}
