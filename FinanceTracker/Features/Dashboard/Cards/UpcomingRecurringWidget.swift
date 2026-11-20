//
//  UpcomingRecurringWidget.swift
//  FinanceTracker
//
//  Created by Codex on 7/31/26.
//

import SwiftUI
import SwiftData
import SageKit

struct UpcomingRecurringWidget: View {
    private struct UpcomingRule: Identifiable {
        let rule: RecurringExpenseRule
        let date: Date

        var id: UUID { rule.id }
    }

    @Query private var recurringRules: [RecurringExpenseRule]

    private let calendar = Calendar.current
    private let maximumRows = 4

    private var visibleRules: [UpcomingRule] {
        recurringRules
            .compactMap { rule in
                guard let date = rule.nextOccurrence(calendar: calendar) else { return nil }
                return UpcomingRule(rule: rule, date: date)
            }
            .sorted { $0.date < $1.date }
            .prefix(maximumRows)
            .map { $0 }
    }

    var body: some View {
        let rules = visibleRules
        VStack(spacing: 0) {
            ForEach(rules) { upcoming in
                UpcomingRecurringRow(rule: upcoming.rule, nextDate: upcoming.date)
                if upcoming.id != rules.last?.id {
                    Divider()
                        .padding(.leading, 48)
                }
            }
        }
    }
}

private struct UpcomingRecurringRow: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.categoryColors) private var categoryColors

    let rule: RecurringExpenseRule
    let nextDate: Date

    private var daysAway: Int {
        UpcomingExpenseDays.count(until: nextDate)
    }

    private var isImminent: Bool { daysAway <= 3 }

    private var tag: ExpenseTag? {
        rule.tags?.first ?? rule.tag
    }

    private var tileColor: Color {
        if config.expenseColorSource == .tag, let tag { return tag.color }
        return rule.category.color(in: categoryColors)
    }

    private var relativeDateDescription: LocalizedStringKey {
        switch daysAway {
        case 0: "Today"
        case 1: "Tomorrow"
        default: "In \(daysAway) days"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            DashboardIconTile(color: tileColor) {
                if let tag {
                    TagGlyphView(tag: tag)
                } else {
                    Image(systemName: "arrow.trianglehead.2.clockwise")
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(rule.name)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Label {
                    Text(nextDate, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                } icon: {
                    Image(systemName: "arrow.trianglehead.2.clockwise")
                }
                .labelStyle(.titleAndIcon)
                .font(.caption)
                .foregroundStyle(.secondary)
                .imageScale(.small)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 4) {
                Text(rule.amount.currencyString(code: config.ledgerCurrencyCode))
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                Text(relativeDateDescription)
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundStyle(isImminent ? .black : .secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(isImminent ? Color.orange : Color.secondary.opacity(0.15), in: .capsule)
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    @Previewable @State var container = try! SageModelContainer.makeRecurringPreview()

    UpcomingRecurringWidget()
        .dashboardCard(verticalPadding: 4)
        .padding()
        .environmentInjection(container: container)
}
