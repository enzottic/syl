import Foundation
import AppIntents
import SwiftUI

public enum ExpenseTimePeriod: String, AppEnum {
    case today
    case yesterday
    case thisWeek
    case lastWeek
    case thisMonth
    case lastMonth

    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "Time Period"

    public static var caseDisplayRepresentations: [ExpenseTimePeriod: DisplayRepresentation] = [
        .today: "Today",
        .yesterday: "Yesterday",
        .thisWeek: "This Week",
        .lastWeek: "Last Week",
        .thisMonth: "This Month",
        .lastMonth: "Last Month",
    ]

    public func dateInterval(for now: Date = .now, calendar: Calendar = .current) -> DateInterval {
        let (unit, isPrevious): (Calendar.Component, Bool) = switch self {
        case .today: (.day, false)
        case .yesterday: (.day, true)
        case .thisWeek: (.weekOfYear, false)
        case .lastWeek: (.weekOfYear, true)
        case .thisMonth: (.month, false)
        case .lastMonth: (.month, true)
        }
        let current = calendar.dateInterval(of: unit, for: now)!
        // Where clocks change at midnight, adding or subtracting a day can miss the day's real start.
        return isPrevious ? calendar.dateInterval(of: unit, for: current.start - 1)! : current
    }

    var dialogDescription: String {
        switch self {
        case .today: "today"
        case .yesterday: "yesterday"
        case .thisWeek: "this week"
        case .lastWeek: "last week"
        case .thisMonth: "this month"
        case .lastMonth: "last month"
        }
    }
}

// The type keeps its original name so saved Shortcuts continue to resolve it.
public struct FindExpensesIntent: AppIntent {
    public static var title: LocalizedStringResource = "Get Spending Total"
    public static var description = IntentDescription(
        "Adds up what was spent in a time period, optionally only for one tag, one category, or expenses whose name contains some text. Returns the total in the ledger's currency."
    )
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(
        title: "Time Period",
        description: "The calendar period to total. Weeks and months follow the device's calendar.",
        default: .thisMonth
    )
    public var timePeriod: ExpenseTimePeriod

    @Parameter(title: "Tag", description: "Only count expenses with this tag.")
    public var tag: ExpenseTagEntity?

    @Parameter(title: "Category", description: "Only count expenses in this category: Needs, Wants, or Savings.")
    public var category: ExpenseCategory?

    @Parameter(title: "Name Contains", description: "Only count expenses whose name contains this text, ignoring case.")
    public var nameFilter: String?

    @Dependency
    var expenseStore: ExpenseStore

    public static var parameterSummary: some ParameterSummary {
        Summary("How much did I spend \(\.$timePeriod)?") {
            \.$tag
            \.$category
            \.$nameFilter
        }
    }

    public init() { }
    
    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<Double> & ShowsSnippetView {
        let interval = timePeriod.dateInterval()
        var expenses = try expenseStore.fetchExpenses(from: interval.start, to: interval.end)

        if let tag {
            expenses = expenses.filter { ($0.tags ?? []).contains { $0.id == tag.id } }
        }
        if let category {
            expenses = expenses.filter { $0.category == category }
        }
        if let nameFilter, !nameFilter.isEmpty {
            expenses = expenses.filter { $0.name.localizedCaseInsensitiveContains(nameFilter) }
        }

        let total = expenses.total
        let period = timePeriod.dialogDescription
        let dialog = Self.dialog(total: total.currencyString, period: period, tag: tag?.name,
                                 category: category, nameFilter: nameFilter)
        let filters = [tag?.name, category?.rawValue, nameFilter.flatMap { $0.isEmpty ? nil : "\u{201C}\($0)\u{201D}" }]
        return .result(
            value: total,
            dialog: IntentDialog(stringLiteral: dialog),
            view: AmountSummarySnippetView(
                title: "Spent \(period)",
                amount: total,
                detail: SpendingSummary.detail(count: expenses.count, filters: filters)
            )
        )
    }

    static func dialog(total: String, period: String, tag: String?, category: ExpenseCategory?, nameFilter: String?) -> String {
        let tag = tag?.lowercased()
        let category = category?.rawValue.lowercased()
        var parts = ["You spent \(total)"]
        if let nameFilter, !nameFilter.isEmpty {
            parts.append("on \"\(nameFilter)\"")
            if let tag { parts.append("tagged \(tag)") }
            if let category { parts.append("in \(category)") }
        } else if let tag {
            parts.append("on \(tag)")
            if let category { parts.append("in \(category)") }
        } else if let category {
            parts.append("on \(category)")
        }
        return (parts + [period]).joined(separator: " ") + "."
    }
}

#if canImport(AppIntents, _version: 301.2)
@available(iOS 27.3, macOS 27.3, *)
extension FindExpensesIntent: ToolIntent { }
#endif
