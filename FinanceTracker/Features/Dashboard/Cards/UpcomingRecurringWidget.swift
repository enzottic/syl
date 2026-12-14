import SwiftUI
import SageKit

struct UpcomingRecurringWidget: View {
    struct UpcomingRule: Identifiable {
        let rule: RecurringExpenseRule
        let date: Date

        var id: UUID { rule.id }

        init?(_ rule: RecurringExpenseRule) {
            guard let next = rule.nextOccurrence() else { return nil }
            self.rule = rule
            date = next
        }
    }

    let upcoming: [UpcomingRule]

    var body: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(upcoming.prefix(5)) { item in
                        UpcomingRecurringCard(rule: item.rule, nextDate: item.date)
                            .frame(width: 150)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        } header: {
            Text("Upcoming Expenses")
                .font(.subheadline)
                .fontWeight(.semibold)
        }
    }
}

private struct UpcomingRecurringCard: View {
    @Environment(AppConfiguration.self) private var config
    let rule: RecurringExpenseRule
    let nextDate: Date

    private var daysAway: Int {
        UpcomingExpenseDays.count(until: nextDate)
    }

    private var isImminent: Bool { daysAway <= 3 }

    private var tag: ExpenseTag? {
        rule.tags?.first ?? rule.tag
    }

    private var relativeDateDescription: String {
        switch daysAway {
        case 0: "Today"
        case 1: "Tomorrow"
        default: "\(daysAway) days away"
        }
    }

    private var accessibilityDescription: String {
        [
            rule.name,
            tag?.name,
            rule.amount.currencyString(code: config.ledgerCurrencyCode),
            relativeDateDescription
        ]
        .compactMap { $0 }
        .joined(separator: ". ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if let tag {
                    TagGlyphView(tag: tag)
                        .font(.title2)
                        .foregroundStyle(tag.color)
                }

                Spacer()

                Text(daysAway == 0 ? "today" : daysAway == 1 ? "1 day" : "\(daysAway)d")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(isImminent ? .black : .secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(isImminent ? Color.orange : Color.secondary.opacity(0.15))
                    .clipShape(Capsule())
            }

            Text(rule.name)
                .font(.subheadline)
                .fontWeight(.medium)
                .lineLimit(1)

            Text(rule.amount.currencyString(code: config.ledgerCurrencyCode))
                .font(.headline)
                .fontWeight(.bold)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityDescription)
    }
}

#Preview {
    @Previewable @State var container = try! SageModelContainer.makeRecurringPreview()

    DashboardView().environmentInjection(container: container)
}
