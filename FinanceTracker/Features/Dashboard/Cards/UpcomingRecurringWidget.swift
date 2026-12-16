import SwiftUI
import SageKit

struct UpcomingRecurringWidget: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.relativeDateReference) private var referenceDate
    @Environment(\.categoryColors) private var categoryColors
    @ScaledMetric(relativeTo: .caption2) private var dateWidth = 42.0
    @ScaledMetric(relativeTo: .body) private var glyphWidth = 20.0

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
        let days = Dictionary(grouping: upcoming.prefix(5)) { Calendar.current.startOfDay(for: $0.date) }
            .sorted { $0.key < $1.key }
        let today = Calendar.current.startOfDay(for: referenceDate)
        VStack(alignment: .leading, spacing: 12) {
            DashboardCardHeader(title: DashboardWidget.upcomingRecurring.title)
            VStack(spacing: 7) {
                ForEach(days, id: \.key) { day in
                    if day.key != days.first?.key {
                        Divider().padding(.leading, dateWidth + 12)
                    }
                    HStack(alignment: .top, spacing: 12) {
                        DashboardDateTile(date: day.key, style: day.key == today ? .today : .regular)
                            .frame(width: dateWidth)
                            .accessibilityHidden(true)
                        VStack(spacing: 0) {
                            ForEach(day.value) { item in
                                expenseRow(item)
                            }
                        }
                        .frame(minHeight: 48)
                    }
                }
            }
        }
        .fontDesign(.rounded)
    }

    private func expenseRow(_ item: UpcomingRule) -> some View {
        let rule = item.rule
        let tag = rule.tags?.first ?? rule.tag
        let tagColor = config.expenseColorSource == .tag ? tag?.color : nil
        let amount = rule.amount.currencyString(code: config.ledgerCurrencyCode)
        return HStack(spacing: 8) {
            TagGlyphView(tag?.glyph ?? .symbol("calendar"))
                .foregroundStyle(tagColor ?? rule.category.color(in: categoryColors))
                .frame(width: glyphWidth)
            ExpenseDetailRow(name: rule.name, amount: amount)
        }
        .font(.body)
        .padding(.vertical, 4)
        .frame(minHeight: 40)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([rule.name, tag?.name, amount, item.date.formatted(date: .complete, time: .omitted)]
            .compactMap { $0 }.joined(separator: ", "))
    }
}

#Preview {
    @Previewable @State var container = try! SageModelContainer.makeRecurringPreview()

    DashboardView().environmentInjection(container: container)
}
