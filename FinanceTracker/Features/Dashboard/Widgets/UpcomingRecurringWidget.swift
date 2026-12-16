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
        let bills = upcoming.prefix(5)
        DashboardCardHeader(.upcomingRecurring, detail: Text("\(bills.count) bills"))
        VStack(spacing: 0) {
            ForEach(bills) { item in
                DashboardBillRow(rule: item.rule, date: item.date)
            }
        }
    }
}

struct DashboardBillRow: View {
    @Environment(AppConfiguration.self) private var config
    let rule: RecurringExpenseRule
    let date: Date
    var showsDueDate = true

    var body: some View {
        let tags = (rule.tags?.isEmpty == false ? rule.tags : rule.tag.map { [$0] }) ?? []
        let amount = rule.amount.currencyString(code: config.ledgerCurrencyCode)
        DashboardExpenseRow(
            name: rule.name, amount: rule.amount, category: rule.category,
            tags: tags, timing: showsDueDate ? .due(date) : .upcoming
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([String(localized: "Upcoming"), rule.name, rule.category.rawValue,
                             tags.first?.name, amount, date.formatted(date: .complete, time: .omitted)]
            .compactMap { $0 }.joined(separator: ", "))
    }
}

#Preview {
    @Previewable @State var container = try! SageModelContainer.makeRecurringPreview()

    DashboardView().environmentInjection(container: container)
}
