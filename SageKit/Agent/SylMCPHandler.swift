//
//  SylMCPHandler.swift
//  SageKit
//

import CoreFoundation
import Foundation
import SwiftData

/// Audit entry recorded whenever an external agent calls Syl's MCP server.
public struct SylMCPActivityEvent: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let method: String
    public let toolName: String?
    public let summary: String
    public let succeeded: Bool

    public init(
        id: UUID = UUID(),
        timestamp: Date = .now,
        method: String,
        toolName: String? = nil,
        summary: String,
        succeeded: Bool
    ) {
        self.id = id
        self.timestamp = timestamp
        self.method = method
        self.toolName = toolName
        self.summary = summary
        self.succeeded = succeeded
    }
}

public enum SylMCPResponse: Equatable, Sendable {
    case json(Data)
    case accepted
}

public struct SylMCPConfiguration: Sendable {
    public var serverName: String
    public var serverVersion: String
    public var isAllowed: @Sendable @MainActor () -> Bool
    public var isReadOnly: @Sendable @MainActor () -> Bool
    public var currencyCodeProvider: @Sendable @MainActor () throws -> String
    public var smartTaggingModeProvider: @Sendable @MainActor () -> SmartTaggingMode
    public var onMutation: @Sendable @MainActor () -> Void
    public var onActivity: @Sendable @MainActor (SylMCPActivityEvent) -> Void

    public init(
        serverName: String = "syl-mcp",
        serverVersion: String = "1.0.0",
        isAllowed: @escaping @Sendable @MainActor () -> Bool = { true },
        isReadOnly: @escaping @Sendable @MainActor () -> Bool = { false },
        currencyCodeProvider: @escaping @Sendable @MainActor () throws -> String = { try LedgerCurrency.requireCode() },
        smartTaggingModeProvider: @escaping @Sendable @MainActor () -> SmartTaggingMode = {
            SmartTaggingMode.stored(in: SagePreferences.defaults) ?? .history
        },
        onMutation: @escaping @Sendable @MainActor () -> Void = {},
        onActivity: @escaping @Sendable @MainActor (SylMCPActivityEvent) -> Void = { _ in }
    ) {
        self.serverName = serverName
        self.serverVersion = serverVersion
        self.isAllowed = isAllowed
        self.isReadOnly = isReadOnly
        self.currencyCodeProvider = currencyCodeProvider
        self.smartTaggingModeProvider = smartTaggingModeProvider
        self.onMutation = onMutation
        self.onActivity = onActivity
    }
}

/// Stateless MCP JSON-RPC 2.0 request handler backed directly by `ExpenseStore`.
@MainActor
public final class SylMCPHandler {
    private static let supportedProtocolVersions = ["2025-06-18", "2025-03-26", "2024-11-05"]
    private static let latestProtocolVersion = supportedProtocolVersions[0]

    private let expenseStore: ExpenseStore
    private let configuration: SylMCPConfiguration
    private var runningCalls: [UUID: (requestID: AnyHashable, task: Task<ToolOutcome, Never>)] = [:]

    public init(expenseStore: ExpenseStore, configuration: SylMCPConfiguration = SylMCPConfiguration()) {
        self.expenseStore = expenseStore
        self.configuration = configuration
    }

    public func handle(requestData: Data) async -> SylMCPResponse {
        let message = try? JSONSerialization.jsonObject(with: requestData)
        if let batch = message as? [Any], !batch.isEmpty { return await handleBatch(batch) }
        guard let object = message as? [String: Any] else {
            return .json(Self.jsonRPCError(id: NSNull(), code: -32700, message: "Parse error: expected a JSON object."))
        }

        let hasID = object.keys.contains("id")
        let idValue: Any = object["id"] ?? NSNull()

        guard (object["jsonrpc"] as? String) == "2.0",
              let method = object["method"] as? String else {
            if !hasID { return .accepted }
            return .json(Self.jsonRPCError(id: idValue, code: -32600, message: "Invalid JSON-RPC 2.0 request."))
        }

        let params = (object["params"] as? [String: Any]) ?? [:]

        // Notifications omit `id` and never produce a JSON-RPC response body.
        if !hasID {
            if method == "notifications/cancelled" { cancelCall(params["requestId"]) }
            return .accepted
        }

        switch method {
        case "initialize":
            let requested = params["protocolVersion"] as? String
            let negotiated = requested.flatMap { Self.supportedProtocolVersions.contains($0) ? $0 : nil }
                ?? Self.latestProtocolVersion
            let result: [String: Any] = [
                "protocolVersion": negotiated,
                "capabilities": [
                    "tools": ["listChanged": false]
                ],
                "serverInfo": [
                    "name": configuration.serverName,
                    "version": configuration.serverVersion
                ],
                "instructions": Self.serverInstructions
            ]
            configuration.onActivity(SylMCPActivityEvent(
                method: method,
                summary: "Connected MCP client (protocol \(negotiated))",
                succeeded: true
            ))
            return .json(Self.jsonRPCResult(id: idValue, result: result))

        case "ping":
            return .json(Self.jsonRPCResult(id: idValue, result: [:]))

        case "tools/list":
            return .json(Self.jsonRPCResult(id: idValue, result: ["tools": Self.toolDefinitions]))

        case "tools/call":
            let rawArguments = params["arguments"] ?? NSNull()
            guard rawArguments is NSNull || rawArguments is [String: Any] else {
                return .json(Self.jsonRPCError(id: idValue, code: -32602, message: "'arguments' must be an object."))
            }
            guard let toolName = params["name"] as? String else {
                return .json(Self.jsonRPCError(id: idValue, code: -32602, message: "Missing required parameter 'name'."))
            }
            let arguments = (params["arguments"] as? [String: Any]) ?? [:]
            let call = Task { await executeTool(name: toolName, arguments: arguments) }
            let callID = UUID()
            if let requestID = idValue as? AnyHashable { runningCalls[callID] = (requestID, call) }
            let outcome = await call.value
            runningCalls[callID] = nil
            configuration.onActivity(SylMCPActivityEvent(
                method: method,
                toolName: toolName,
                summary: outcome.auditSummary,
                succeeded: !outcome.isError
            ))
            if call.isCancelled && outcome.isError { return .accepted }
            return .json(Self.jsonRPCResult(id: idValue, result: outcome.mcpPayload))

        default:
            return .json(Self.jsonRPCError(id: idValue, code: -32601, message: "Method not found: '\(method)'."))
        }
    }

    /// Protocol version 2025-03-26 requires servers to accept JSON-RPC batches.
    private func handleBatch(_ batch: [Any]) async -> SylMCPResponse {
        var replies: [Data] = []
        for entry in batch {
            guard let object = entry as? [String: Any], let data = try? JSONSerialization.data(withJSONObject: object) else {
                replies.append(Self.jsonRPCError(id: NSNull(), code: -32600, message: "Invalid JSON-RPC 2.0 request."))
                continue
            }
            if case .json(let reply) = await handle(requestData: data) { replies.append(reply) }
        }
        guard !replies.isEmpty else { return .accepted }
        return .json(Data("[".utf8) + Data(replies.joined(separator: Data(",".utf8))) + Data("]".utf8))
    }

    // MARK: - Tool Dispatch

    /// Every agent shares this server, so a request ID that two of them are using is ambiguous and cancels neither.
    private func cancelCall(_ requestID: Any?) {
        guard let requestID = requestID as? AnyHashable else { return }
        let matches = runningCalls.values.filter { $0.requestID == requestID }
        if matches.count == 1 { matches[0].task.cancel() }
    }

    private struct ToolOutcome {
        let text: String
        let structured: Any?
        let isError: Bool
        let auditSummary: String

        var mcpPayload: [String: Any] {
            var payload: [String: Any] = [
                "content": [["type": "text", "text": text]],
                "isError": isError
            ]
            if let structured, JSONSerialization.isValidJSONObject(structured) {
                payload["structuredContent"] = structured
            }
            return payload
        }
    }

    private func executeTool(name: String, arguments: [String: Any]) async -> ToolOutcome {
        do {
            try Self.rejectUnknownArguments(arguments, for: name)
            switch name {
            case "get_ledger_context":
                return try handleGetLedgerContext(arguments)
            case "add_expenses":
                return try await handleAddExpenses(arguments)
            case "search_expenses":
                return try handleSearchExpenses(arguments)
            case "get_budget_status":
                return try handleGetBudgetStatus(arguments)
            case "get_upcoming_recurring":
                return try handleGetUpcomingRecurring(arguments)
            case "update_expense":
                return try handleUpdateExpense(arguments)
            case "delete_expense":
                return try handleDeleteExpense(arguments)
            default:
                return ToolOutcome(
                    text: "Unknown tool '\(name)'. Call tools/list to see available tools.",
                    structured: nil,
                    isError: true,
                    auditSummary: "Rejected unknown tool '\(name)'"
                )
            }
        } catch is CancellationError {
            return ToolOutcome(
                text: "Cancelled. Nothing was saved.",
                structured: nil,
                isError: true,
                auditSummary: "\(name) was cancelled"
            )
        } catch {
            return ToolOutcome(
                text: error.localizedDescription,
                structured: nil,
                isError: true,
                auditSummary: "\(name) failed: \(error.localizedDescription)"
            )
        }
    }

    // MARK: - Tool Implementations

    private func handleGetLedgerContext(_ arguments: [String: Any]) throws -> ToolOutcome {
        let recentLimit = try Self.optionalInt(arguments, "recentLimit") ?? 20
        let currencyCode = try configuration.currencyCodeProvider()
        let snapshot = try expenseStore.ledgerContext(currencyCode: currencyCode, recentLimit: recentLimit)
        let jsonObject = try Self.encodeToJSONObject(snapshot)
        let prettyJSON = try Self.encodePrettyJSON(snapshot)
        return ToolOutcome(
            text: prettyJSON,
            structured: jsonObject,
            isError: false,
            auditSummary: "Read ledger context (\(currencyCode), \(snapshot.tags.count) tags, \(snapshot.recentExpenses.count) recent)"
        )
    }

    private func handleAddExpenses(_ arguments: [String: Any]) async throws -> ToolOutcome {
        let dryRun = try Self.optionalBool(arguments, "dryRun") ?? false
        if !dryRun, let blocked = blockedAddOutcome() { return blocked }

        guard let rawExpenses = arguments["expenses"] as? [[String: Any]] else {
            throw MCPToolError.invalidArguments("'expenses' must be an array of expense objects.")
        }

        let currencyCode = try configuration.currencyCodeProvider()
        let expectedCurrency = try Self.optionalString(arguments, "currency")?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let createMissingTags = try Self.optionalBool(arguments, "createMissingTags") ?? false
        let useSmartTagging = try Self.optionalBool(arguments, "useSmartTagging") ?? true

        let items = try Self.parseBatchItems(rawExpenses)
        let options = ExpenseBatchOptions(
            expectedCurrencyCode: expectedCurrency?.isEmpty == false ? expectedCurrency : nil,
            createMissingTags: createMissingTags,
            useSmartTagging: useSmartTagging,
            smartTaggingMode: configuration.smartTaggingModeProvider(),
            dryRun: dryRun
        )

        let batch = try await expenseStore.prepareBatch(items, currencyCode: currencyCode, options: options)
        let result: ExpenseBatchResult
        if dryRun {
            result = batch.preview
        } else {
            // Smart tagging can take minutes, and settings may have changed while it ran.
            if let blocked = blockedAddOutcome() { return blocked }
            let currentCode = try ExpenseBatchValidation.currency(configuration.currencyCodeProvider())
            guard batch.currencyCode == currentCode else {
                throw ExpenseBatchError.currencyMismatch(expected: currentCode, actual: batch.currencyCode)
            }
            result = try expenseStore.commit(batch)
        }

        if !dryRun && !result.added.isEmpty {
            configuration.onMutation()
        }

        let jsonObject = try Self.encodeToJSONObject(result)
        let prettyJSON = try Self.encodePrettyJSON(result)
        let verb = dryRun ? "Previewed" : "Added"
        let total = result.totalAddedAmount.currencyString(code: result.currencyCode)
        let skipNote = result.skipped.isEmpty ? "" : ", skipped \(result.skipped.count)"
        return ToolOutcome(
            text: prettyJSON,
            structured: jsonObject,
            isError: false,
            auditSummary: "\(verb) \(result.added.count) expense(s) (\(total))\(skipNote)"
        )
    }

    private func blockedAddOutcome() -> ToolOutcome? {
        if !configuration.isAllowed() {
            return ToolOutcome(
                text: "Agent access is turned off. Turn it on under Agents in Syl's settings on this Mac.",
                structured: nil,
                isError: true,
                auditSummary: "Blocked add_expenses while agent access is off"
            )
        }
        if configuration.isReadOnly() {
            return ToolOutcome(
                text: "Agent access is read-only. Turn off Read Only under Agents in Syl's settings on this Mac to add expenses (or pass dryRun: true to preview).",
                structured: nil,
                isError: true,
                auditSummary: "Blocked add_expenses while in read-only mode"
            )
        }
        return nil
    }

    private func handleSearchExpenses(_ arguments: [String: Any]) throws -> ToolOutcome {
        let currencyCode = try configuration.currencyCodeProvider()
        let startDate = try Self.optionalDate(arguments, field: "startDate")
        let endDate = try Self.optionalDate(arguments, field: "endDate")
        let text = try Self.optionalString(arguments, "text")

        var category: ExpenseCategory?
        if let rawCategory = try Self.optionalString(arguments, "category"),
           !rawCategory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let parsed = ExpenseBatchValidation.parseCategory(rawCategory) else {
                throw MCPToolError.invalidArguments("Invalid category '\(rawCategory)'. Must be Needs, Wants, or Savings.")
            }
            category = parsed
        }

        let tagNames = try Self.optionalStrings(arguments, "tagNames") ?? []
        let minimumAmount = try Self.optionalDouble(arguments, "minimumAmount")
        let maximumAmount = try Self.optionalDouble(arguments, "maximumAmount")

        var order: ExpenseSearchOrder = .newest
        if let rawOrder = try Self.optionalString(arguments, "order"),
           !rawOrder.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let parsed = ExpenseSearchOrder(rawValue: rawOrder.lowercased()) else {
                throw MCPToolError.invalidArguments("Invalid order '\(rawOrder)'. Use newest, oldest, largest, or smallest.")
            }
            order = parsed
        }

        let limit = try Self.optionalInt(arguments, "limit")
        let criteria = ExpenseSearchCriteria(
            startDate: startDate,
            endDate: endDate,
            text: text,
            category: category,
            tagNames: tagNames,
            minimumAmount: minimumAmount,
            maximumAmount: maximumAmount,
            order: order,
            limit: limit
        )
        let result = try expenseStore.searchExpenses(criteria)

        struct SearchPayload: Codable {
            let currencyCode: String
            let matchCount: Int
            let returnedCount: Int
            let total: Double
            let expenses: [ExpenseRecord]
        }

        let payload = SearchPayload(
            currencyCode: currencyCode,
            matchCount: result.matchCount,
            returnedCount: result.expenses.count,
            total: result.total,
            expenses: result.expenses.map(ExpenseRecord.init(expense:))
        )
        return ToolOutcome(
            text: try Self.encodePrettyJSON(payload),
            structured: try Self.encodeToJSONObject(payload),
            isError: false,
            auditSummary: "Searched expenses (\(result.matchCount) match(es), returning \(result.expenses.count))"
        )
    }

    private func handleGetBudgetStatus(_ arguments: [String: Any]) throws -> ToolOutcome {
        let currencyCode = try configuration.currencyCodeProvider()
        let monthDate: Date
        if let rawMonth = try Self.optionalString(arguments, "month"),
           !rawMonth.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let parsed = Self.parseYearMonth(rawMonth) else {
                throw MCPToolError.invalidArguments("Invalid month '\(rawMonth)'. Use YYYY-MM (e.g. 2026-12).")
            }
            monthDate = parsed
        } else {
            monthDate = .now
        }

        var filterCategory: ExpenseCategory?
        if let rawCategory = try Self.optionalString(arguments, "category"),
           !rawCategory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let parsed = ExpenseBatchValidation.parseCategory(rawCategory) else {
                throw MCPToolError.invalidArguments("Invalid category '\(rawCategory)'. Must be Needs, Wants, or Savings.")
            }
            filterCategory = parsed
        }

        let snapshot = try expenseStore.monthlySnapshot(for: monthDate, calendar: Self.gregorian(matching: .current))
        let categoriesToReport = filterCategory.map { [$0] } ?? ExpenseCategory.allCases
        let breakdowns = categoriesToReport.map { category -> LedgerCategorySummary in
            let budget = snapshot.budget.amount(for: category)
            let spent = snapshot.spent[category]
            return LedgerCategorySummary(
                name: category.rawValue,
                description: category.description,
                monthlyBudget: budget,
                monthlySpent: spent,
                monthlyRemaining: budget - spent
            )
        }

        struct BudgetPayload: Codable {
            let currencyCode: String
            let month: String
            let monthlyIncome: Int
            let totalBudget: Double
            let totalSpent: Double
            let totalRemaining: Double
            let categories: [LedgerCategorySummary]
        }

        let totalBudget = snapshot.budget.amount(for: nil)
        let totalSpent = snapshot.spent.total
        let payload = BudgetPayload(
            currencyCode: currencyCode,
            month: Self.yearMonth(for: monthDate),
            monthlyIncome: snapshot.budget.income,
            totalBudget: totalBudget,
            totalSpent: totalSpent,
            totalRemaining: totalBudget - totalSpent,
            categories: breakdowns
        )
        return ToolOutcome(
            text: try Self.encodePrettyJSON(payload),
            structured: try Self.encodeToJSONObject(payload),
            isError: false,
            auditSummary: "Checked budget status for \(payload.month)"
        )
    }

    private func handleGetUpcomingRecurring(_ arguments: [String: Any]) throws -> ToolOutcome {
        let currencyCode = try configuration.currencyCodeProvider()
        let rawDays = try Self.optionalInt(arguments, "days") ?? 30
        let days = min(max(rawDays, 1), 365)
        let upcoming = try expenseStore.upcomingRecurringExpenses(within: days)

        struct UpcomingItem: Codable {
            let name: String
            let amount: Double
            let category: String
            let dueDate: Date
        }
        struct UpcomingPayload: Codable {
            let currencyCode: String
            let daysAhead: Int
            let count: Int
            let total: Double
            let upcoming: [UpcomingItem]
        }

        let items = upcoming.map {
            UpcomingItem(name: $0.name, amount: $0.amount, category: $0.category.rawValue, dueDate: $0.date)
        }
        let payload = UpcomingPayload(
            currencyCode: currencyCode,
            daysAhead: days,
            count: items.count,
            total: upcoming.reduce(0) { $0 + $1.amount },
            upcoming: items
        )
        return ToolOutcome(
            text: try Self.encodePrettyJSON(payload),
            structured: try Self.encodeToJSONObject(payload),
            isError: false,
            auditSummary: "Listed \(items.count) upcoming recurring expense(s) in next \(days) days"
        )
    }

    private func handleUpdateExpense(_ arguments: [String: Any]) throws -> ToolOutcome {
        if configuration.isReadOnly() {
            return ToolOutcome(
                text: "Agent access is read-only. Turn off Read Only under Agents in Syl's settings on this Mac to update expenses.",
                structured: nil,
                isError: true,
                auditSummary: "Blocked update_expense while in read-only mode"
            )
        }

        guard let idString = arguments["id"] as? String, let expenseID = UUID(uuidString: idString) else {
            throw MCPToolError.invalidArguments("A valid UUID 'id' is required.")
        }

        let currencyCode = try configuration.currencyCodeProvider()

        var newName: String?
        if let rawName = try Self.optionalString(arguments, "name") {
            let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                throw MCPToolError.invalidArguments("Expense 'name' cannot be empty.")
            }
            newName = trimmed
        }

        var newAmount: Double?
        if arguments.keys.contains("amount"), !(arguments["amount"] is NSNull) {
            guard let decimal = Self.decimalValue(arguments["amount"]),
                  let validated = MonetaryAmount.ledgerValue(decimal, currencyCode: currencyCode) else {
                throw MCPToolError.invalidArguments("Invalid 'amount' for ledger currency \(currencyCode).")
            }
            newAmount = validated
        }

        var newCategory: ExpenseCategory?
        if let rawCategory = try Self.optionalString(arguments, "category") {
            guard let parsed = ExpenseBatchValidation.parseCategory(rawCategory) else {
                throw MCPToolError.invalidArguments("Invalid category '\(rawCategory)'. Must be Needs, Wants, or Savings.")
            }
            newCategory = parsed
        }

        let newDate = try Self.optionalDate(arguments, field: "date")
        let newNote = try Self.optionalString(arguments, "note")?.trimmingCharacters(in: .whitespacesAndNewlines)

        var replacementTagIDs: [UUID]?
        let rawTagIDs = try Self.optionalStrings(arguments, "tagIds")
        let rawTagNames = try Self.optionalStrings(arguments, "tags")
        if rawTagIDs != nil || rawTagNames != nil {
            let allTags = try expenseStore.fetchAllTags()
            let tagsByID = Dictionary(grouping: allTags, by: \.id)
            let tagsByLowerName = Dictionary(grouping: allTags) {
                $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            }
            var resolved: [UUID] = []
            var seen = Set<UUID>()
            if let rawTagIDs {
                for rawID in rawTagIDs {
                    guard let uuid = UUID(uuidString: rawID),
                          let matches = tagsByID[uuid], matches.count == 1 else {
                        throw MCPToolError.invalidArguments("Unknown or ambiguous tag ID '\(rawID)'.")
                    }
                    if seen.insert(uuid).inserted { resolved.append(uuid) }
                }
            }
            if let rawTagNames {
                for rawTag in rawTagNames {
                    let key = rawTag.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    guard !key.isEmpty else { continue }
                    guard let matches = tagsByLowerName[key], !matches.isEmpty else {
                        throw MCPToolError.invalidArguments("Unknown tag '\(rawTag)'.")
                    }
                    guard matches.count == 1 else {
                        throw MCPToolError.invalidArguments("More than one saved tag matches '\(rawTag)'.")
                    }
                    if seen.insert(matches[0].id).inserted { resolved.append(matches[0].id) }
                }
            }
            replacementTagIDs = resolved
        }

        guard newName != nil || newAmount != nil || newCategory != nil
                || newDate != nil || newNote != nil || replacementTagIDs != nil else {
            throw MCPToolError.invalidArguments("Provide at least one field to update: name, amount, category, date, tags/tagIds, or note.")
        }

        _ = try expenseStore.updateExpenseAndSave(id: expenseID) { model, context in
            if let newName { model.name = newName }
            if let newAmount { model.amount = newAmount }
            if let newCategory { model.category = newCategory }
            if let newDate { model.date = newDate }
            if let newNote { model.note = newNote }
            if let replacementTagIDs { model.tags = try ExpenseStore.tags(withIDs: replacementTagIDs, in: context) }
        }

        configuration.onMutation()

        let refreshedContext = ModelContext(expenseStore.modelContainer)
        guard let updatedModel = try refreshedContext.fetch(FetchDescriptor<Expense>(
            predicate: #Predicate { $0.id == expenseID }
        )).first else {
            throw ExpenseStore.WriteError.expenseNotFound
        }
        let record = ExpenseRecord(expense: updatedModel)
        return ToolOutcome(
            text: try Self.encodePrettyJSON(record),
            structured: try Self.encodeToJSONObject(record),
            isError: false,
            auditSummary: "Updated '\(record.name)' (\(record.amount.currencyString(code: currencyCode)))"
        )
    }

    private func handleDeleteExpense(_ arguments: [String: Any]) throws -> ToolOutcome {
        if configuration.isReadOnly() {
            return ToolOutcome(
                text: "Agent access is read-only. Turn off Read Only under Agents in Syl's settings on this Mac to delete expenses.",
                structured: nil,
                isError: true,
                auditSummary: "Blocked delete_expense while in read-only mode"
            )
        }

        guard let idString = arguments["id"] as? String, let expenseID = UUID(uuidString: idString) else {
            throw MCPToolError.invalidArguments("A valid UUID 'id' is required.")
        }

        let currencyCode = try configuration.currencyCodeProvider()
        guard let existing = try expenseStore.fetchExpenses(with: [expenseID]).first else {
            throw ExpenseStore.WriteError.expenseNotFound
        }
        let record = ExpenseRecord(expense: existing)

        let confirmed = try Self.optionalBool(arguments, "confirm") ?? false
        if !confirmed {
            struct ConfirmPreview: Codable {
                let deleted: Bool
                let requiresConfirmation: Bool
                let message: String
                let expense: ExpenseRecord
            }
            let preview = ConfirmPreview(
                deleted: false,
                requiresConfirmation: true,
                message: "Pass confirm: true to permanently delete '\(record.name)' (\(record.amount.currencyString(code: currencyCode))).",
                expense: record
            )
            return ToolOutcome(
                text: try Self.encodePrettyJSON(preview),
                structured: try Self.encodeToJSONObject(preview),
                isError: false,
                auditSummary: "Requested delete confirmation for '\(record.name)'"
            )
        }

        try expenseStore.deleteExpenseAndSave(id: expenseID)
        configuration.onMutation()

        struct DeletedPayload: Codable {
            let deleted: Bool
            let expense: ExpenseRecord
        }
        let payload = DeletedPayload(deleted: true, expense: record)
        return ToolOutcome(
            text: try Self.encodePrettyJSON(payload),
            structured: try Self.encodeToJSONObject(payload),
            isError: false,
            auditSummary: "Deleted '\(record.name)' (\(record.amount.currencyString(code: currencyCode)))"
        )
    }

    // MARK: - Parsing & Encoding Helpers

    private static func parseBatchItems(_ raw: [[String: Any]]) throws -> [ExpenseBatchItem] {
        var items: [ExpenseBatchItem] = []
        var issues: [ExpenseBatchIssue] = []
        for (index, object) in raw.enumerated() {
            do {
                try rejectUnknownKeys(in: object, allowed: batchItemProperties)
                items.append(try parseBatchItem(object))
            } catch {
                issues.append(ExpenseBatchIssue(
                    index: index, name: object["name"] as? String ?? "", message: error.localizedDescription
                ))
            }
        }
        guard issues.isEmpty else { throw ExpenseBatchError.validationFailed(issues) }
        return items
    }

    private static func parseBatchItem(_ object: [String: Any]) throws -> ExpenseBatchItem {
        guard let amount = decimalValue(object["amount"]) else {
            throw MCPToolError.invalidArguments("Missing or invalid numeric 'amount'.")
        }
        var item = ExpenseBatchItem(
            name: try optionalString(object, "name") ?? "",
            amount: amount,
            tagNames: try optionalStrings(object, "tags") ?? [],
            note: try optionalString(object, "note") ?? ""
        )
        if let rawID = try optionalString(object, "id") {
            guard let id = UUID(uuidString: rawID) else {
                throw MCPToolError.invalidArguments("Invalid UUID for 'id'.")
            }
            item.id = id
        }
        if let rawCategory = try optionalString(object, "category"),
           !rawCategory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let category = ExpenseBatchValidation.parseCategory(rawCategory) else {
                throw MCPToolError.invalidArguments("Invalid category '\(rawCategory)'. Must be Needs, Wants, or Savings.")
            }
            item.category = category
        }
        if let date = try optionalDate(object, field: "date") { item.date = date }
        item.tagIDs = try (optionalStrings(object, "tagIds") ?? []).map { rawID in
            guard let id = UUID(uuidString: rawID) else {
                throw MCPToolError.invalidArguments("Invalid tag UUID '\(rawID)'.")
            }
            return id
        }
        return item
    }

    private static func rejectUnknownArguments(_ arguments: [String: Any], for tool: String) throws {
        guard let definition = toolDefinitions.first(where: { $0["name"] as? String == tool }),
              let schema = definition["inputSchema"] as? [String: Any],
              let properties = schema["properties"] as? [String: Any] else { return }
        try rejectUnknownKeys(in: arguments, allowed: properties)
    }

    /// Ignoring a misspelled `dry_run` would save a batch the caller only meant to preview.
    private static func rejectUnknownKeys(in object: [String: Any], allowed: [String: Any]) throws {
        let unknown = object.keys.filter { allowed[$0] == nil }.sorted()
        guard unknown.isEmpty else {
            let names = unknown.map { "'\($0)'" }.joined(separator: ", ")
            throw MCPToolError.invalidArguments(
                "Unknown argument \(names). Supported: \(allowed.keys.sorted().joined(separator: ", "))."
            )
        }
    }

    /// Null counts as absent. Any other mistyped value is an error: ignoring `"dryRun": "true"` would save a preview.
    private static func optional<Value>(
        _ arguments: [String: Any], _ key: String, _ expected: String, _ convert: (Any) -> Value?
    ) throws -> Value? {
        guard let raw = arguments[key], !(raw is NSNull) else { return nil }
        guard let value = convert(raw) else { throw MCPToolError.invalidArguments("'\(key)' must be \(expected).") }
        return value
    }

    private static func optionalString(_ arguments: [String: Any], _ key: String) throws -> String? {
        try optional(arguments, key, "a string") { $0 as? String }
    }

    private static func optionalStrings(_ arguments: [String: Any], _ key: String) throws -> [String]? {
        try optional(arguments, key, "an array of strings") { $0 as? [String] }
    }

    private static func optionalBool(_ arguments: [String: Any], _ key: String) throws -> Bool? {
        try optional(arguments, key, "true or false", boolValue)
    }

    private static func optionalInt(_ arguments: [String: Any], _ key: String) throws -> Int? {
        try optional(arguments, key, "a whole number") { doubleValue($0).flatMap(Int.init(exactly:)) }
    }

    private static func optionalDouble(_ arguments: [String: Any], _ key: String) throws -> Double? {
        try optional(arguments, key, "a number", doubleValue)
    }

    private static func optionalDate(_ arguments: [String: Any], field: String) throws -> Date? {
        guard let raw = try optionalString(arguments, field) else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let date = ExpenseBatchValidation.parseDate(trimmed) else {
            throw MCPToolError.invalidArguments("Invalid '\(field)' value '\(raw)'. Use YYYY-MM-DD or ISO-8601.")
        }
        return date
    }

    /// `YYYY-MM` is always Gregorian, whichever calendar the device uses.
    private static func gregorian(matching calendar: Calendar) -> Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian
    }

    static func yearMonth(for date: Date, calendar: Calendar = .current) -> String {
        let components = gregorian(matching: calendar).dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", components.year!, components.month!)
    }

    static func parseYearMonth(_ raw: String, calendar: Calendar = .current) -> Date? {
        let parts = raw.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "-")
        guard parts.count == 2,
              parts[0].count == 4, parts[1].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]),
              (1...12).contains(month) else { return nil }
        return gregorian(matching: calendar).date(from: DateComponents(year: year, month: month, day: 15))
    }

    private static func decimalValue(_ value: Any?) -> Decimal? {
        if let text = value as? String { return BatchAddExpensesIntent.parseAmount(text) }
        return doubleValue(value).flatMap { BatchAddExpensesIntent.parseAmount(String($0)) }
    }

    private static func boolValue(_ value: Any?) -> Bool? {
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let d = number.doubleValue
        return d.isFinite ? d : nil
    }

    private static func encodePrettyJSON<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(value)
        return String(decoding: data, as: UTF8.self)
    }

    private static func encodeToJSONObject<T: Encodable>(_ value: T) throws -> Any {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(value)
        return try JSONSerialization.jsonObject(with: data)
    }

    private static func jsonRPCResult(id: Any, result: [String: Any]) -> Data {
        let envelope: [String: Any] = [
            "jsonrpc": "2.0",
            "id": id,
            "result": result
        ]
        return (try? JSONSerialization.data(withJSONObject: envelope, options: [.sortedKeys])) ?? Data("{}".utf8)
    }

    private static func jsonRPCError(id: Any, code: Int, message: String) -> Data {
        let envelope: [String: Any] = [
            "jsonrpc": "2.0",
            "id": id,
            "error": [
                "code": code,
                "message": message
            ]
        ]
        return (try? JSONSerialization.data(withJSONObject: envelope, options: [.sortedKeys])) ?? Data("{}".utf8)
    }

    private enum MCPToolError: LocalizedError {
        case invalidArguments(String)

        var errorDescription: String? {
            switch self {
            case .invalidArguments(let message): message
            }
        }
    }

    // MARK: - MCP Server Metadata & Tool Schemas

    private static let serverInstructions = """
    You are connected to Syl, a personal expense tracker synced via the user's private iCloud database.
    Workflow for adding a list of expenses:
    1. Call `get_ledger_context` first to inspect the ledger's currency, existing tags, categories (Needs, Wants, Savings), and recent expenses (to avoid duplicates and match naming/tagging conventions).
    2. Never convert currencies: Syl records every amount directly in its single ledger currency. Pass `currency` to `add_expenses` as a safety guard when you know the currency of the input list.
    3. Use `add_expenses` for both single and bulk additions. It validates all items upfront and commits atomically. Pass deterministic or freshly generated UUIDs in each item's `id` field so retries are idempotent and never create duplicates.
    4. Use negative amounts for refunds. Dates accept YYYY-MM-DD or ISO-8601.
    5. For destructive deletions, `delete_expense` previews first and requires `confirm: true`.
    """

    private static let batchItemProperties: [String: Any] = [
        "id": [
            "type": "string",
            "format": "uuid",
            "description": "Optional UUID for idempotent retries. If an expense with this ID already exists in Syl, it is skipped instead of duplicated."
        ],
        "name": [
            "type": "string",
            "description": "What the money was spent on (store, service, or item)."
        ],
        "amount": [
            "type": "number",
            "description": "Amount in Syl's ledger currency (never converted). Use a negative number for refunds."
        ],
        "category": [
            "type": "string",
            "enum": ["Needs", "Wants", "Savings"],
            "description": "Optional if Syl has prior history for the expense name or tag; otherwise required."
        ],
        "date": [
            "type": "string",
            "description": "When the expense occurred (YYYY-MM-DD or ISO-8601). Defaults to now."
        ],
        "tags": [
            "type": "array",
            "items": ["type": "string"],
            "description": "Existing tag names to attach (matched case-insensitively)."
        ],
        "tagIds": [
            "type": "array",
            "items": ["type": "string", "format": "uuid"],
            "description": "Existing tag UUIDs to attach."
        ],
        "note": [
            "type": "string",
            "description": "Optional note."
        ]
    ]

    private static let toolDefinitions: [[String: Any]] = [
        [
            "name": "get_ledger_context",
            "description": "Returns Syl's active currency, categories with monthly budgets and spending, all user tags (IDs, names, emoji), and recent expenses so you can avoid duplicates and classify accurately before adding expenses.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "recentLimit": [
                        "type": "integer",
                        "description": "Number of most recent expenses to include (0 to 100, default 20).",
                        "minimum": 0,
                        "maximum": 100
                    ]
                ],
                "additionalProperties": false
            ],
            "annotations": [
                "readOnlyHint": true,
                "destructiveHint": false,
                "idempotentHint": true,
                "openWorldHint": false
            ]
        ],
        [
            "name": "add_expenses",
            "description": "Atomically validates and adds one or more expenses to Syl. Validates every item upfront before saving anything. Supports idempotent retries via caller-supplied UUIDs, category inference from history/tags, smart tagging, and dry-run preview.",
            "inputSchema": [
                "type": "object",
                "required": ["expenses"],
                "properties": [
                    "expenses": [
                        "type": "array",
                        "minItems": 1,
                        "maxItems": ExpenseBatchValidation.maximumBatchSize,
                        "description": "Expenses to add.",
                        "items": [
                            "type": "object",
                            "required": ["name", "amount"],
                            "properties": batchItemProperties,
                            "additionalProperties": false
                        ]
                    ],
                    "currency": [
                        "type": "string",
                        "description": "Optional ISO currency code safety check (e.g. USD). Fails if it does not match Syl's ledger currency."
                    ],
                    "createMissingTags": [
                        "type": "boolean",
                        "description": "When true, unknown tag names are created automatically. Defaults to false."
                    ],
                    "useSmartTagging": [
                        "type": "boolean",
                        "description": "When true and an expense has no tags specified, Syl suggests a tag from history/AI. Defaults to true."
                    ],
                    "dryRun": [
                        "type": "boolean",
                        "description": "When true, validates and previews what would be added/skipped without writing to Syl. Defaults to false."
                    ]
                ],
                "additionalProperties": false
            ],
            "annotations": [
                "readOnlyHint": false,
                "destructiveHint": false,
                "idempotentHint": false,
                "openWorldHint": false
            ]
        ],
        [
            "name": "search_expenses",
            "description": "Searches Syl expenses by date range, text, category, tags, or amount range and returns matching records with total.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "startDate": ["type": "string", "description": "Inclusive start date (YYYY-MM-DD or ISO-8601)."],
                    "endDate": ["type": "string", "description": "Inclusive end date (YYYY-MM-DD or ISO-8601)."],
                    "text": ["type": "string", "description": "Substring to match in expense name, note, or tag names."],
                    "category": ["type": "string", "enum": ["Needs", "Wants", "Savings"]],
                    "tagNames": ["type": "array", "items": ["type": "string"]],
                    "minimumAmount": ["type": "number"],
                    "maximumAmount": ["type": "number"],
                    "order": ["type": "string", "enum": ["newest", "oldest", "largest", "smallest"]],
                    "limit": ["type": "integer", "minimum": 1, "maximum": 100]
                ],
                "additionalProperties": false
            ],
            "annotations": [
                "readOnlyHint": true,
                "destructiveHint": false,
                "idempotentHint": true,
                "openWorldHint": false
            ]
        ],
        [
            "name": "get_budget_status",
            "description": "Returns monthly budget limits, spent amounts, and remaining budget overall and per category.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "month": ["type": "string", "description": "Month in YYYY-MM format. Defaults to the current month."],
                    "category": ["type": "string", "enum": ["Needs", "Wants", "Savings"]]
                ],
                "additionalProperties": false
            ],
            "annotations": [
                "readOnlyHint": true,
                "destructiveHint": false,
                "idempotentHint": true,
                "openWorldHint": false
            ]
        ],
        [
            "name": "get_upcoming_recurring",
            "description": "Lists upcoming recurring expenses (bills and subscriptions) due within the given number of days.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "days": ["type": "integer", "minimum": 1, "maximum": 365, "description": "Days ahead to inspect (default 30)."]
                ],
                "additionalProperties": false
            ],
            "annotations": [
                "readOnlyHint": true,
                "destructiveHint": false,
                "idempotentHint": true,
                "openWorldHint": false
            ]
        ],
        [
            "name": "update_expense",
            "description": "Updates one or more fields of an existing expense by its UUID.",
            "inputSchema": [
                "type": "object",
                "required": ["id"],
                "properties": [
                    "id": ["type": "string", "format": "uuid"],
                    "name": ["type": "string"],
                    "amount": ["type": "number"],
                    "category": ["type": "string", "enum": ["Needs", "Wants", "Savings"]],
                    "date": ["type": "string", "description": "YYYY-MM-DD or ISO-8601"],
                    "tags": ["type": "array", "items": ["type": "string"], "description": "Replaces the expense's tags with these tag names."],
                    "tagIds": ["type": "array", "items": ["type": "string", "format": "uuid"], "description": "Replaces the expense's tags with these tag UUIDs."],
                    "note": ["type": "string", "description": "Replaces the note; empty string clears it."]
                ],
                "additionalProperties": false
            ],
            "annotations": [
                "readOnlyHint": false,
                "destructiveHint": true,
                "idempotentHint": true,
                "openWorldHint": false
            ]
        ],
        [
            "name": "delete_expense",
            "description": "Deletes a single expense by UUID (keeping any recurring rule intact). First call without confirm returns a preview; pass confirm: true to permanently delete.",
            "inputSchema": [
                "type": "object",
                "required": ["id"],
                "properties": [
                    "id": ["type": "string", "format": "uuid"],
                    "confirm": ["type": "boolean", "description": "Must be true to perform the deletion."]
                ],
                "additionalProperties": false
            ],
            "annotations": [
                "readOnlyHint": false,
                "destructiveHint": true,
                "idempotentHint": false,
                "openWorldHint": false
            ]
        ]
    ]
}
