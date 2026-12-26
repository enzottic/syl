import SageKit
import SwiftUI

struct SplitConfirmationPage: View {
    @ScaledMetric(relativeTo: .largeTitle) private var amountFontSize: CGFloat = 48
    @Environment(AppConfiguration.self) private var config
    @Binding var draft: ExpenseEntryDraft
    let shareDescription: String
    let allTags: [ExpenseTag]
    let aiSuggestedTagID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            summary
            VStack(alignment: .leading, spacing: 10) {
                Text("Category")
                    .font(.headline)
                    .foregroundStyle(DashboardCardStyle.label)
                    .accessibilityAddTraits(.isHeader)
                ExpenseCategoryTiles(category: $draft.category)
            }
            TagPicker(tags: allTags, selectedTags: $draft.tags, aiSuggestedTagID: aiSuggestedTagID)
        }
        .sensoryFeedback(.selection, trigger: draft.category)
        .sensoryFeedback(.selection, trigger: draft.tags.map(\.id))
    }

    private var summary: some View {
        VStack(spacing: 4) {
            Text("Add your share")
                .font(.headline)
            Text((draft.amount ?? 0).currencyString(code: config.ledgerCurrencyCode))
                .font(.system(size: amountFontSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.3)
            Text(draft.name)
                .font(.title3.bold())
            Text(shareDescription)
                .font(.subheadline)
                .foregroundStyle(DashboardCardStyle.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("split-summary")
    }
}
