import SageKit
import SwiftUI

struct SplitConfirmationPage: View {
    @ScaledMetric(relativeTo: .largeTitle) private var amountFontSize: CGFloat = 48
    @Binding var acceptance: SplitAcceptance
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
                ExpenseCategoryTiles(category: $acceptance.draft.category)
            }
            TagPicker(tags: allTags, selectedTags: $acceptance.draft.tags, aiSuggestedTagID: aiSuggestedTagID)
        }
        .sensoryFeedback(.selection, trigger: acceptance.draft.category)
        .sensoryFeedback(.selection, trigger: acceptance.draft.tags.map(\.id))
    }

    private var summary: some View {
        VStack(spacing: 4) {
            Text("Add your share")
                .font(.headline)
            Text((acceptance.draft.amount ?? 0).currencyString(code: acceptance.ledgerCurrencyCode))
                .font(.system(size: amountFontSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.3)
            Text(acceptance.draft.name)
                .font(.title3.bold())
            Text(acceptance.shareDescription)
                .font(.subheadline)
                .foregroundStyle(DashboardCardStyle.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("split-summary")
    }
}
