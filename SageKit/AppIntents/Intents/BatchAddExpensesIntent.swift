//
//  BatchAddExpensesIntent.swift
//  SageKit
//

import AppIntents
import CoreFoundation
import Foundation
import SwiftData
import WidgetKit

public struct BatchAddExpensesIntent: AppIntent {
    public static var title: LocalizedStringResource = "Add Multiple Expenses"
    public static var description = IntentDescription(
        "Records a list of expenses in Syl atomically from a JSON array. Each item supports name, amount, optional category (Needs, Wants, Savings), optional date (YYYY-MM-DD or ISO-8601), optional tags (array of tag names), optional note, and optional id (UUID for safe retries)."
    )
    public static var openAppWhenRun: Bool = false
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(
        title: "Expenses JSON",
        description: "JSON array of expense objects, e.g. [{\"name\":\"Coffee\",\"amount\":4.5,\"category\":\"Wants\"}]."
    )
    public var expensesJSON: String

    @Parameter(
        title: "Create Missing Tags",
        description: "When enabled, unknown tag names in the batch are created automatically.",
        default: false
    )
    public var createMissingTags: Bool

    @Dependency
    var expenseStore: ExpenseStore

    var currencyCodeProvider: @Sendable () throws -> String = { try LedgerCurrency.requireCode() }
    var smartTaggingModeProvider: @Sendable () -> SmartTaggingMode = {
        SmartTaggingMode.stored(in: SagePreferences.defaults) ?? .history
    }

    public static var parameterSummary: some ParameterSummary {
        Summary("Add expenses from \(\.$expensesJSON)") {
            \.$createMissingTags
        }
    }

    public init() { }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let preview = try await executeBatch(dryRun: true)
        if !preview.added.isEmpty {
            let count = preview.added.count
            let noun = count == 1 ? "expense" : "expenses"
            let total = preview.totalAddedAmount.currencyString(code: preview.currencyCode)
            try await requestConfirmation(dialog: "Add \(count) \(noun) totaling \(total) to Syl?")
        }
        let result = try await commitBatch()
        let json = try Self.encodeResult(result)
        return .result(value: json, dialog: IntentDialog(stringLiteral: Self.summaryDialog(for: result)))
    }

    /// Commits without the system confirmation prompt so tests can exercise the full write path.
    @MainActor
    func commitBatch() async throws -> ExpenseBatchResult {
        let result = try await executeBatch(dryRun: false)
        if !result.added.isEmpty {
            WidgetCenter.shared.reloadAllTimelines()
        }
        return result
    }

    @MainActor
    private func executeBatch(dryRun: Bool) async throws -> ExpenseBatchResult {
        try expenseStore.requireAvailable()
        let currencyCode = try currencyCodeProvider()
        let items = try Self.parseItems(from: expensesJSON)
        return try await expenseStore.addExpensesAndSave(
            items,
            currencyCode: currencyCode,
            options: ExpenseBatchOptions(
                createMissingTags: createMissingTags,
                useSmartTagging: true,
                smartTaggingMode: smartTaggingModeProvider(),
                dryRun: dryRun
            )
        )
    }

    static func parseItems(from jsonString: String) throws -> [ExpenseBatchItem] {
        guard let data = jsonString.data(using: .utf8),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw BatchIntentError.invalidJSON
        }
        var items: [ExpenseBatchItem] = []
        var issues: [ExpenseBatchIssue] = []

        for (index, object) in raw.enumerated() {
            let name = (object["name"] as? String) ?? ""

            var parsedID: UUID?
            if let idValue = object["id"] {
                if let idString = idValue as? String, let uuid = UUID(uuidString: idString) {
                    parsedID = uuid
                } else if !(idValue is NSNull) {
                    issues.append(ExpenseBatchIssue(index: index, name: name, message: "Invalid UUID for 'id'."))
                    continue
                }
            }

            guard let amount = parseDecimal(object["amount"]) else {
                issues.append(ExpenseBatchIssue(index: index, name: name, message: "Missing or invalid numeric 'amount'."))
                continue
            }

            var category: ExpenseCategory?
            if let rawCategory = object["category"] as? String,
               !rawCategory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                guard let parsed = ExpenseBatchValidation.parseCategory(rawCategory) else {
                    issues.append(ExpenseBatchIssue(
                        index: index,
                        name: name,
                        message: "Invalid category '\(rawCategory)'. Must be Needs, Wants, or Savings."
                    ))
                    continue
                }
                category = parsed
            }

            var date: Date = .now
            if let rawDate = object["date"] as? String,
               !rawDate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                guard let parsed = ExpenseBatchValidation.parseDate(rawDate) else {
                    issues.append(ExpenseBatchIssue(
                        index: index,
                        name: name,
                        message: "Invalid date '\(rawDate)'. Use YYYY-MM-DD or ISO-8601."
                    ))
                    continue
                }
                date = parsed
            }

            let tagNames = (object["tags"] as? [String]) ?? []
            var tagIDs: [UUID] = []
            if let rawTagIDs = object["tagIds"] as? [String] {
                for rawTagID in rawTagIDs {
                    guard let uuid = UUID(uuidString: rawTagID) else {
                        issues.append(ExpenseBatchIssue(index: index, name: name, message: "Invalid tag UUID '\(rawTagID)'."))
                        continue
                    }
                    tagIDs.append(uuid)
                }
            }
            let note = (object["note"] as? String) ?? ""

            items.append(ExpenseBatchItem(
                id: parsedID,
                name: name,
                amount: amount,
                category: category,
                date: date,
                tagIDs: tagIDs,
                tagNames: tagNames,
                note: note
            ))
        }

        if !issues.isEmpty {
            throw ExpenseBatchError.validationFailed(issues)
        }
        return items
    }

    static func parseDecimal(_ raw: Any?) -> Decimal? {
        if let string = raw as? String {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  let decimal = Decimal(string: trimmed, locale: Locale(identifier: "en_US_POSIX")),
                  !decimal.isNaN else { return nil }
            return decimal
        }
        if let number = raw as? NSNumber {
            guard CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
            let doubleValue = number.doubleValue
            guard doubleValue.isFinite else { return nil }
            return Decimal(string: String(doubleValue), locale: Locale(identifier: "en_US_POSIX"))
        }
        return nil
    }

    private static func encodeResult(_ result: ExpenseBatchResult) throws -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(result)
        return String(decoding: data, as: UTF8.self)
    }

    private static func summaryDialog(for result: ExpenseBatchResult) -> String {
        let addedCount = result.added.count
        let skippedCount = result.skipped.count
        if addedCount == 0 && skippedCount > 0 {
            return "All \(skippedCount) expenses were already in Syl. Nothing new was added."
        }
        let noun = addedCount == 1 ? "expense" : "expenses"
        let total = result.totalAddedAmount.currencyString(code: result.currencyCode)
        if skippedCount > 0 {
            return "Added \(addedCount) \(noun) totaling \(total) to Syl and skipped \(skippedCount) duplicate(s)."
        }
        return "Added \(addedCount) \(noun) totaling \(total) to Syl."
    }

    public enum BatchIntentError: LocalizedError, Equatable {
        case invalidJSON

        public var errorDescription: String? {
            switch self {
            case .invalidJSON:
                return "Expenses JSON must be a valid JSON array of expense objects."
            }
        }
    }
}

// Released Xcode lacks the 27.3 SDK, and the `@AppIntent(.tool)` macro would make the whole type 27.3+.
#if canImport(AppIntents, _version: 301.2)
@available(iOS 27.3, *)
extension BatchAddExpensesIntent: ToolIntent { }
#endif
