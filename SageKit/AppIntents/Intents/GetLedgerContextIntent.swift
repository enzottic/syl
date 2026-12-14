//
//  GetLedgerContextIntent.swift
//  SageKit
//

import AppIntents
import Foundation

public struct GetLedgerContextIntent: AppIntent {
    public static var title: LocalizedStringResource = "Get Syl Ledger Context"
    public static var description = IntentDescription(
        "Returns Syl's active currency, categories, budget totals, available tags, and recent expenses as JSON so an assistant can classify and deduplicate new expenses accurately."
    )
    public static var openAppWhenRun: Bool = false
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(
        title: "Recent Expense Limit",
        description: "How many recent expenses to include (0 to 50). Defaults to 15.",
        default: 15,
        inclusiveRange: (0, 50)
    )
    public var recentLimit: Int

    @Dependency
    var expenseStore: ExpenseStore

    var currencyCodeProvider: @Sendable () throws -> String = { try LedgerCurrency.requireCode() }

    public static var parameterSummary: some ParameterSummary {
        Summary("Get Syl ledger context") {
            \.$recentLimit
        }
    }

    public init() { }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let currencyCode = try currencyCodeProvider()
        let snapshot = try expenseStore.ledgerContext(currencyCode: currencyCode, recentLimit: recentLimit)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(snapshot)
        let json = String(decoding: data, as: UTF8.self)
        let spent = snapshot.totalSpentThisMonth.currencyString(code: currencyCode)
        let dialog = "Ledger currency is \(currencyCode) with \(snapshot.tags.count) tag(s) and \(spent) spent this month."
        return .result(value: json, dialog: IntentDialog(stringLiteral: dialog))
    }
}

// Released Xcode lacks the 27.3 SDK, and the `@AppIntent(.tool)` macro would make the whole type 27.3+.
#if canImport(AppIntents, _version: 301.2)
@available(iOS 27.3, *)
extension GetLedgerContextIntent: ToolIntent { }
#endif
