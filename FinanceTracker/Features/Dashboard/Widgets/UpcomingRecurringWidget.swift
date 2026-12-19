import SwiftUI
import SwiftData
import SageKit

struct UpcomingRecurringRule: Identifiable {
    let rule: RecurringExpenseRule
    let date: Date

    var id: PersistentIdentifier { rule.persistentModelID }

    static func sorted(_ rules: [RecurringExpenseRule], asOf now: Date) -> [Self] {
        rules.compactMap { rule -> Self? in
            // A pending catch-up occurrence can outlive the schedule's end date.
            if let end = rule.endDate, end < now { return nil }
            guard let date = rule.nextOccurrence(after: now) else { return nil }
            return Self(rule: rule, date: date)
        }.sorted { $0.date < $1.date }
    }
}

struct UpcomingRecurringWidget: View {
    @Environment(AppRouter.self) private var appRouter
    let upcoming: [UpcomingRecurringRule]

    var body: some View {
        let bills = upcoming.prefix(5)
        DashboardPair {
            DashboardCardHeader(.upcomingRecurring)
        } trailing: {
            DashboardHeaderButton(title: "See All") {
                appRouter.navigate(to: .settings(.recurringExpenses))
            }
            .accessibilityIdentifier("see-all-recurring-expenses-button")
        }
        VStack(spacing: 0) {
            ForEach(bills) { item in
                DashboardBillRow(rule: item.rule, date: item.date)
            }
        }
    }
}

struct DashboardBillRow: View {
    enum Style {
        case dueDate, upcoming, schedule
    }

    @Environment(AppConfiguration.self) private var config
    @Environment(\.calendar) private var calendar
    let rule: RecurringExpenseRule
    let date: Date
    var style: Style = .dueDate

    private var frequency: String? {
        guard style == .schedule else { return nil }
        return rule.frequency == .biweekly ? String(localized: "Every 2 weeks") : rule.frequency.rawValue
    }

    var body: some View {
        // SwiftUI can render a departing row after SwiftData detaches its rule.
        if rule.modelContext != nil && !rule.isDeleted {
            let tags = (rule.tags?.isEmpty == false ? rule.tags : rule.tag.map { [$0] }) ?? []
            let amount = rule.amount.currencyString(code: config.ledgerCurrencyCode)
            let ends = style == .schedule && rule.endDate.map { calendar.isDate($0, inSameDayAs: date) } == true
            let fullDate = date.formatted(date: .complete, time: .omitted)
            DashboardExpenseRow(
                name: rule.name, amount: rule.amount, category: rule.category,
                tags: tags, timing: style == .upcoming ? .upcoming : .due(date, ends: ends),
                amountDetail: frequency.map { Text($0) }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([String(localized: "Upcoming"), rule.name, rule.category.rawValue,
                                 tags.first?.name, amount, frequency, ends ? String(localized: "Ends \(fullDate)") : fullDate]
                .compactMap { $0 }.joined(separator: ", "))
        }
    }
}

#Preview {
    @Previewable @State var container = try! SageModelContainer.makeRecurringPreview()

    DashboardView().environmentInjection(container: container)
}
