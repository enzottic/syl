import AppIntents
import Foundation
import WidgetKit

public struct BatchAddExpensesIntent: AppIntent {
    public static var title: LocalizedStringResource = "Add Multiple Expenses"
    public static var description = IntentDescription(
        "Records a JSON array of expenses in Syl in one transaction. Include name and amount, with optional category (Needs, Wants, Savings), date (YYYY-MM-DD or ISO-8601), tags (names), tagIds (UUIDs), note, and id (UUID for safe retries)."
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

    @Dependency var expenseStore: ExpenseStore
    var currencyCodeProvider: @Sendable () throws -> String = { try LedgerCurrency.requireCode() }

    public static var parameterSummary: some ParameterSummary {
        Summary("Add expenses from \(\.$expensesJSON)") {
            \.$createMissingTags
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let batch = try await prepareBatch()
        let count = batch.entries.count
        if count > 0 {
            let noun = count == 1 ? "expense" : "expenses"
            let total = batch.entries.reduce(0) { $0 + $1.amount }.currencyString(code: batch.currencyCode)
            try await requestConfirmation(dialog: "Add \(count) \(noun) totaling \(total) to Syl?")
        }
        let result = try commitBatch(batch)
        return .result(value: try ShortcutJSON.encode(result), dialog: IntentDialog(stringLiteral: Self.summaryDialog(for: result)))
    }

    @MainActor
    func prepareBatch() async throws -> ExpenseBatchPlan {
        try expenseStore.requireAvailable()
        let code = try currencyCodeProvider()
        let items = try Self.parseItems(from: expensesJSON)
        return try await expenseStore.prepareBatch(
            items, currencyCode: code, options: ExpenseBatchOptions(createMissingTags: createMissingTags)
        )
    }

    @MainActor
    func commitBatch(_ batch: ExpenseBatchPlan) throws -> ExpenseBatchResult {
        let current = try ExpenseBatchValidation.currency(currencyCodeProvider())
        guard batch.currencyCode == current else {
            throw ExpenseBatchError.currencyMismatch(expected: current, actual: batch.currencyCode)
        }
        let result = try expenseStore.commit(batch)
        if !result.added.isEmpty { WidgetCenter.shared.reloadAllTimelines() }
        return result
    }

    static func parseItems(from json: String) throws -> [ExpenseBatchItem] {
        guard let rows = try? JSONDecoder().decode([Row].self, from: Data(json.utf8)) else {
            throw BatchIntentError.invalidJSON
        }
        var items: [ExpenseBatchItem] = []
        var issues: [ExpenseBatchIssue] = []
        for (index, row) in rows.enumerated() {
            do { items.append(try row.item(at: index)) }
            catch { issues.append(error) }
        }
        guard issues.isEmpty else { throw ExpenseBatchError.validationFailed(issues) }
        return items
    }

    /// Decimal(string:) alone accepts a valid prefix of "12.50USD" or "1,25".
    static func parseAmount(_ text: String) -> Decimal? {
        let number = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard number.wholeMatch(of: #/[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?/#) != nil else { return nil }
        return Decimal(string: number, locale: Locale(identifier: "en_US_POSIX"))
    }

    private struct Row: Decodable {
        let id: String?
        let name: String?
        let amount: Amount?
        let category: String?
        let date: String?
        let tags: [String]?
        let tagIds: [String]?
        let note: String?

        func item(at index: Int) throws(ExpenseBatchIssue) -> ExpenseBatchItem {
            func issue(_ message: String) -> ExpenseBatchIssue {
                ExpenseBatchIssue(index: index, name: name ?? "", message: message)
            }
            guard let amount = amount?.value else { throw issue("Missing or invalid numeric 'amount'.") }
            var item = ExpenseBatchItem(name: name ?? "", amount: amount, tagNames: tags ?? [], note: note ?? "")
            if let id {
                guard let uuid = UUID(uuidString: id) else { throw issue("Invalid UUID for 'id'.") }
                item.id = uuid
            }
            if let category, !category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                guard let value = ExpenseBatchValidation.parseCategory(category) else {
                    throw issue("Invalid category '\(category)'. Must be Needs, Wants, or Savings.")
                }
                item.category = value
            }
            if let date, !date.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                guard let value = ExpenseBatchValidation.parseDate(date) else {
                    throw issue("Invalid date '\(date)'. Use YYYY-MM-DD or ISO-8601.")
                }
                item.date = value
            }
            for tag in tagIds ?? [] {
                guard let uuid = UUID(uuidString: tag) else { throw issue("Invalid tag UUID '\(tag)'.") }
                item.tagIDs.append(uuid)
            }
            return item
        }
    }

    private struct Amount: Decodable {
        let value: Decimal?

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let text = try? container.decode(String.self) {
                value = BatchAddExpensesIntent.parseAmount(text)
            } else {
                value = try? container.decode(Decimal.self)
            }
        }
    }

    static func summaryDialog(for result: ExpenseBatchResult) -> String {
        let count = result.added.count
        let skipped = result.skipped.count
        if count == 0 {
            let subject = skipped == 1 ? "That expense was" : "All \(skipped) expenses were"
            return "\(subject) already in Syl. Nothing new was added."
        }
        let noun = count == 1 ? "expense" : "expenses"
        let total = result.totalAddedAmount.currencyString(code: result.currencyCode)
        let skippedText = skipped > 0 ? " and skipped \(skipped) \(skipped == 1 ? "duplicate" : "duplicates")" : ""
        return "Added \(count) \(noun) totaling \(total) to Syl\(skippedText)."
    }

    public enum BatchIntentError: LocalizedError, Equatable {
        case invalidJSON

        public var errorDescription: String? {
            "Expenses JSON must be an array of expense objects. Use strings for text fields and arrays of strings for tags and tagIds."
        }
    }
}

enum ShortcutJSON {
    static func encode(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }
}

#if canImport(AppIntents, _version: 301.2)
@available(iOS 27.3, macOS 27.3, *)
extension BatchAddExpensesIntent: ToolIntent { }
#endif
