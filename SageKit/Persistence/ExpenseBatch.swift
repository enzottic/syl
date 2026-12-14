//
//  ExpenseBatch.swift
//  SageKit
//

import Foundation
import SwiftData
import UIKit

/// Input for one expense in an atomic batch write.
public struct ExpenseBatchItem: Equatable, Sendable {
    public var id: UUID?
    public var name: String
    public var amount: Decimal
    public var category: ExpenseCategory?
    public var date: Date
    public var tagIDs: [UUID]
    public var tagNames: [String]
    public var note: String

    public init(
        id: UUID? = nil,
        name: String,
        amount: Decimal,
        category: ExpenseCategory? = nil,
        date: Date = .now,
        tagIDs: [UUID] = [],
        tagNames: [String] = [],
        note: String = ""
    ) {
        self.id = id
        self.name = name
        self.amount = amount
        self.category = category
        self.date = date
        self.tagIDs = tagIDs
        self.tagNames = tagNames
        self.note = note
    }
}

public struct ExpenseBatchOptions: Equatable, Sendable {
    /// If set, must match the ledger's active currency code. Syl never converts currencies.
    public var expectedCurrencyCode: String?
    /// When true, unknown tag names are created automatically instead of failing validation.
    public var createMissingTags: Bool
    /// When true, items without explicit tags consult `TagSuggestionService`.
    public var useSmartTagging: Bool
    /// Overrides the stored smart tagging preference when non-nil.
    public var smartTaggingMode: SmartTaggingMode?
    /// Validates, resolves inferences, and reports duplicates without modifying persistence.
    public var dryRun: Bool

    public init(
        expectedCurrencyCode: String? = nil,
        createMissingTags: Bool = false,
        useSmartTagging: Bool = true,
        smartTaggingMode: SmartTaggingMode? = nil,
        dryRun: Bool = false
    ) {
        self.expectedCurrencyCode = expectedCurrencyCode
        self.createMissingTags = createMissingTags
        self.useSmartTagging = useSmartTagging
        self.smartTaggingMode = smartTaggingMode
        self.dryRun = dryRun
    }
}

/// Codable snapshot of a persisted or staged expense for Shortcuts.
public struct ExpenseRecord: Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let amount: Double
    public let category: String
    public let date: Date
    public let tags: [String]
    public let tagIDs: [UUID]
    public let note: String
    public let isRecurring: Bool

    public init(
        id: UUID,
        name: String,
        amount: Double,
        category: String,
        date: Date,
        tags: [String],
        tagIDs: [UUID],
        note: String,
        isRecurring: Bool
    ) {
        self.id = id
        self.name = name
        self.amount = amount
        self.category = category
        self.date = date
        self.tags = tags
        self.tagIDs = tagIDs
        self.note = note
        self.isRecurring = isRecurring
    }

    @MainActor
    public init(expense: Expense) {
        let sortedTags = (expense.tags ?? []).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        self.init(
            id: expense.id,
            name: expense.name,
            amount: expense.amount,
            category: expense.category.rawValue,
            date: expense.date,
            tags: sortedTags.map(\.name),
            tagIDs: sortedTags.map(\.id),
            note: expense.note,
            isRecurring: expense.recurringExpenseId != nil
        )
    }
}

public struct ExpenseBatchAddedItem: Codable, Equatable, Sendable {
    public let expense: ExpenseRecord
    public let inferredCategory: Bool
    public let suggestedTagName: String?

    public init(expense: ExpenseRecord, inferredCategory: Bool, suggestedTagName: String?) {
        self.expense = expense
        self.inferredCategory = inferredCategory
        self.suggestedTagName = suggestedTagName
    }
}

public struct ExpenseBatchSkippedItem: Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let reason: String

    public init(id: UUID, name: String, reason: String) {
        self.id = id
        self.name = name
        self.reason = reason
    }
}

public struct ExpenseBatchResult: Codable, Equatable, Sendable {
    public let dryRun: Bool
    public let currencyCode: String
    public let added: [ExpenseBatchAddedItem]
    public let skipped: [ExpenseBatchSkippedItem]
    public let createdTags: [String]
    public let totalAddedAmount: Double

    public init(
        dryRun: Bool,
        currencyCode: String,
        added: [ExpenseBatchAddedItem],
        skipped: [ExpenseBatchSkippedItem],
        createdTags: [String],
        totalAddedAmount: Double
    ) {
        self.dryRun = dryRun
        self.currencyCode = currencyCode
        self.added = added
        self.skipped = skipped
        self.createdTags = createdTags
        self.totalAddedAmount = totalAddedAmount
    }
}

public struct ExpenseBatchIssue: Codable, Equatable, Sendable {
    public let index: Int
    public let name: String
    public let message: String

    public init(index: Int, name: String, message: String) {
        self.index = index
        self.name = name
        self.message = message
    }
}

public enum ExpenseBatchError: LocalizedError, Equatable, Sendable {
    case emptyBatch
    case tooManyItems(max: Int)
    case invalidCurrency(String)
    case currencyMismatch(expected: String, actual: String)
    case validationFailed([ExpenseBatchIssue])

    public var errorDescription: String? {
        switch self {
        case .emptyBatch:
            return "Provide at least one expense to add."
        case .tooManyItems(let max):
            return "A single batch can include at most \(max) expenses."
        case .invalidCurrency(let code):
            return "Invalid currency code '\(code)'."
        case .currencyMismatch(let expected, let actual):
            return "Currency mismatch: this batch specifies \(actual), but Syl's ledger uses \(expected). Syl does not convert currencies."
        case .validationFailed(let issues):
            let lines = issues.map { issue in
                let label = issue.name.isEmpty ? "item #\(issue.index + 1)" : "item #\(issue.index + 1) ('\(issue.name)')"
                return "\(label): \(issue.message)"
            }
            return "Could not add batch because \(issues.count) item(s) failed validation:\n" + lines.joined(separator: "\n")
        }
    }
}

public struct LedgerTagSummary: Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let emoji: String
    public let symbolName: String?
    public let isHiddenFromExpenseEntry: Bool
    public let budget: Double?

    public init(
        id: UUID,
        name: String,
        emoji: String,
        symbolName: String?,
        isHiddenFromExpenseEntry: Bool,
        budget: Double?
    ) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.symbolName = symbolName
        self.isHiddenFromExpenseEntry = isHiddenFromExpenseEntry
        self.budget = budget
    }
}

public struct LedgerCategorySummary: Codable, Equatable, Sendable {
    public let name: String
    public let description: String
    public let monthlyBudget: Double
    public let monthlySpent: Double
    public let monthlyRemaining: Double

    public init(
        name: String,
        description: String,
        monthlyBudget: Double,
        monthlySpent: Double,
        monthlyRemaining: Double
    ) {
        self.name = name
        self.description = description
        self.monthlyBudget = monthlyBudget
        self.monthlySpent = monthlySpent
        self.monthlyRemaining = monthlyRemaining
    }
}

public struct LedgerContextSnapshot: Codable, Equatable, Sendable {
    public let currencyCode: String
    public let fractionDigits: Int
    public let monthlyIncome: Int
    public let totalBudget: Double
    public let totalSpentThisMonth: Double
    public let categories: [LedgerCategorySummary]
    public let tags: [LedgerTagSummary]
    public let recentExpenses: [ExpenseRecord]

    public init(
        currencyCode: String,
        fractionDigits: Int,
        monthlyIncome: Int,
        totalBudget: Double,
        totalSpentThisMonth: Double,
        categories: [LedgerCategorySummary],
        tags: [LedgerTagSummary],
        recentExpenses: [ExpenseRecord]
    ) {
        self.currencyCode = currencyCode
        self.fractionDigits = fractionDigits
        self.monthlyIncome = monthlyIncome
        self.totalBudget = totalBudget
        self.totalSpentThisMonth = totalSpentThisMonth
        self.categories = categories
        self.tags = tags
        self.recentExpenses = recentExpenses
    }
}

/// Decimal minor-unit validation and date/category parsing for Shortcuts.
public enum ExpenseBatchValidation {
    public static let maximumBatchSize = 500

    /// Validates a `Decimal` against the ledger currency's minor units without rounding.
    public static func validatedAmount(_ decimal: Decimal, currencyCode: String) -> Double? {
        guard !decimal.isNaN, LedgerCurrency.validatedCode(currencyCode) != nil else { return nil }
        var original = decimal
        var rounded = Decimal.zero
        NSDecimalRound(&rounded, &original, LedgerCurrency.fractionDigits(for: currencyCode), .plain)
        let value = NSDecimalNumber(decimal: original).doubleValue
        guard original == rounded,
              MonetaryAmount.isValid(value, currencyCode: currencyCode) else { return nil }
        return value
    }

    public static func parseCategory(_ raw: String) -> ExpenseCategory? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return ExpenseCategory.allCases.first {
            $0.rawValue.caseInsensitiveCompare(trimmed) == .orderedSame
        }
    }

    /// Parses ISO-8601 timestamps (with or without fractional seconds) or local `YYYY-MM-DD` dates.
    public static func parseDate(_ raw: String, calendar: Calendar = .current) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Date-only `YYYY-MM-DD` maps to local noon so timezone offsets do not shift the calendar day.
        if trimmed.count == 10 {
            let parts = trimmed.split(separator: "-")
            if parts.count == 3,
               parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
               let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) {
                var components = DateComponents()
                components.calendar = calendar
                components.timeZone = calendar.timeZone
                components.year = year
                components.month = month
                components.day = day
                components.hour = 12
                components.minute = 0
                components.second = 0
                if let date = calendar.date(from: components),
                   calendar.component(.year, from: date) == year,
                   calendar.component(.month, from: date) == month,
                   calendar.component(.day, from: date) == day {
                    return date
                }
                return nil
            }
        }

        let fractionalStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        if let date = try? fractionalStyle.parseStrategy.parse(trimmed) {
            return date
        }
        if let date = try? Date(trimmed, strategy: .iso8601) {
            return date
        }
        return nil
    }
}

extension ExpenseStore {
    /// Returns currency, budgets, tags, and recent expenses so an agent can avoid duplicates
    /// and match the user's existing naming and tagging conventions.
    public func ledgerContext(
        currencyCode: String,
        recentLimit: Int = 20,
        month: Date = .now
    ) throws -> LedgerContextSnapshot {
        try requireAvailable()
        guard LedgerCurrency.validatedCode(currencyCode) != nil else {
            throw ExpenseBatchError.invalidCurrency(currencyCode)
        }
        let clampedLimit = min(max(recentLimit, 0), 100)
        let tags = try fetchAllTags().map { tag in
            LedgerTagSummary(
                id: tag.id,
                name: tag.name,
                emoji: tag.emoji,
                symbolName: tag.symbolName,
                isHiddenFromExpenseEntry: tag.isHiddenFromExpenseEntry,
                budget: tag.budget
            )
        }
        let recent = clampedLimit > 0
            ? try fetchRecentExpenses(limit: clampedLimit).map(ExpenseRecord.init(expense:))
            : []
        let monthExpenses = try fetchExpenses(for: month)
        let categories = ExpenseCategory.allCases.map { category -> LedgerCategorySummary in
            let budgetAmount = budget(for: category)
            let spent = monthExpenses.filter { $0.category == category }.total
            return LedgerCategorySummary(
                name: category.rawValue,
                description: category.description,
                monthlyBudget: budgetAmount,
                monthlySpent: spent,
                monthlyRemaining: budgetAmount - spent
            )
        }
        return LedgerContextSnapshot(
            currencyCode: currencyCode,
            fractionDigits: LedgerCurrency.fractionDigits(for: currencyCode),
            monthlyIncome: totalMonthlyIncome,
            totalBudget: totalBudget(),
            totalSpentThisMonth: monthExpenses.total,
            categories: categories,
            tags: tags,
            recentExpenses: recent
        )
    }

    /// Atomically validates and saves a batch of expenses in one isolated write transaction.
    /// Caller-provided UUIDs are idempotent: existing IDs are skipped rather than duplicated.
    public func addExpensesAndSave(
        _ items: [ExpenseBatchItem],
        currencyCode: String,
        options: ExpenseBatchOptions = ExpenseBatchOptions(),
        save: (ModelContext) throws -> Void = { try $0.save() }
    ) async throws -> ExpenseBatchResult {
        try requireAvailable()
        guard !items.isEmpty else { throw ExpenseBatchError.emptyBatch }
        guard items.count <= ExpenseBatchValidation.maximumBatchSize else {
            throw ExpenseBatchError.tooManyItems(max: ExpenseBatchValidation.maximumBatchSize)
        }
        let normalizedCurrency = currencyCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard let validatedLedgerCurrency = LedgerCurrency.validatedCode(normalizedCurrency) else {
            throw ExpenseBatchError.invalidCurrency(currencyCode)
        }
        if let expected = options.expectedCurrencyCode {
            let normalizedExpected = expected.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard let validatedExpected = LedgerCurrency.validatedCode(normalizedExpected) else {
                throw ExpenseBatchError.invalidCurrency(expected)
            }
            guard validatedExpected == validatedLedgerCurrency else {
                throw ExpenseBatchError.currencyMismatch(expected: validatedLedgerCurrency, actual: validatedExpected)
            }
        }

        let existingTags = try fetchAllTags()
        let tagsByID = Dictionary(grouping: existingTags, by: \.id)
        let tagsByLowerName = Dictionary(grouping: existingTags) {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        let availableTagList = existingTags.map(\.name).joined(separator: ", ")

        let explicitIDs = items.compactMap(\.id)
        let existingExpenseIDs: Set<UUID>
        if explicitIDs.isEmpty {
            existingExpenseIDs = []
        } else {
            existingExpenseIDs = Set(try fetchExpenses(with: explicitIDs).map(\.id))
        }

        let effectiveSmartTaggingMode = options.smartTaggingMode
            ?? SmartTaggingMode.stored(in: preferences)
            ?? .history

        struct StagedExpense {
            let id: UUID
            let name: String
            let amount: Double
            let category: ExpenseCategory
            let date: Date
            let existingTagIDs: [UUID]
            let newTagKeys: [String]
            let displayTagNames: [String]
            let note: String
            let inferredCategory: Bool
            let suggestedTagName: String?
        }

        var issues: [ExpenseBatchIssue] = []
        var staged: [StagedExpense] = []
        var skipped: [ExpenseBatchSkippedItem] = []
        var seenExplicitIDs = Set<UUID>()
        var pendingNewTags: [String: String] = [:] // lowercase key -> canonical display name
        var pendingNewTagOrder: [String] = []

        for (index, item) in items.enumerated() {
            let trimmedName = item.name.trimmingCharacters(in: .whitespacesAndNewlines)

            if let explicitID = item.id {
                if !seenExplicitIDs.insert(explicitID).inserted {
                    issues.append(ExpenseBatchIssue(
                        index: index,
                        name: trimmedName,
                        message: "Duplicate id \(explicitID.uuidString) appears more than once in this batch."
                    ))
                    continue
                }
                if existingExpenseIDs.contains(explicitID) {
                    skipped.append(ExpenseBatchSkippedItem(
                        id: explicitID,
                        name: trimmedName.isEmpty ? explicitID.uuidString : trimmedName,
                        reason: "An expense with this ID already exists in Syl."
                    ))
                    continue
                }
            }

            var itemIssues: [String] = []

            if trimmedName.isEmpty {
                itemIssues.append("Expense name is required.")
            }

            let validatedAmount = ExpenseBatchValidation.validatedAmount(item.amount, currencyCode: validatedLedgerCurrency)
            if validatedAmount == nil {
                itemIssues.append("Invalid amount '\(item.amount)' for \(validatedLedgerCurrency) (must be finite, nonzero, within 1 billion, and match \(LedgerCurrency.fractionDigits(for: validatedLedgerCurrency)) decimal places).")
            }

            if !item.date.timeIntervalSinceReferenceDate.isFinite
                || RecurringExpenseOccurrence.safeMilliseconds(item.date) == nil {
                itemIssues.append("Invalid expense date.")
            }

            var resolvedExistingTagIDs: [UUID] = []
            var seenTagIDs = Set<UUID>()
            var resolvedNewTagKeys: [String] = []
            var seenNewTagKeys = Set<String>()
            var resolvedTagDisplayNames: [String] = []

            for tagID in item.tagIDs {
                let matches = tagsByID[tagID] ?? []
                if matches.isEmpty {
                    itemIssues.append("Unknown tag ID '\(tagID.uuidString)'.")
                } else if matches.count > 1 {
                    itemIssues.append("Ambiguous tag ID '\(tagID.uuidString)'.")
                } else if let tag = matches.first, seenTagIDs.insert(tag.id).inserted {
                    resolvedExistingTagIDs.append(tag.id)
                    resolvedTagDisplayNames.append(tag.name)
                }
            }

            for rawTagName in item.tagNames {
                let trimmedTag = rawTagName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmedTag.isEmpty else { continue }
                let key = trimmedTag.lowercased()
                let matches = tagsByLowerName[key] ?? []
                if matches.count > 1 {
                    itemIssues.append("More than one saved tag matches '\(trimmedTag)'.")
                } else if let tag = matches.first {
                    if seenTagIDs.insert(tag.id).inserted {
                        resolvedExistingTagIDs.append(tag.id)
                        resolvedTagDisplayNames.append(tag.name)
                    }
                } else if options.createMissingTags {
                    if pendingNewTags[key] == nil {
                        pendingNewTags[key] = trimmedTag
                        pendingNewTagOrder.append(key)
                    }
                    if seenNewTagKeys.insert(key).inserted {
                        resolvedNewTagKeys.append(key)
                        resolvedTagDisplayNames.append(pendingNewTags[key] ?? trimmedTag)
                    }
                } else {
                    let hint = availableTagList.isEmpty ? "No tags exist yet." : "Available tags: \(availableTagList)."
                    itemIssues.append("Unknown tag '\(trimmedTag)'. \(hint) Pass createMissingTags: true to create it.")
                }
            }

            var suggestedTagName: String?
            if resolvedExistingTagIDs.isEmpty && resolvedNewTagKeys.isEmpty
                && itemIssues.isEmpty && options.useSmartTagging && !trimmedName.isEmpty {
                if let suggestion = await TagSuggestionService().suggestTag(
                    forExpenseNamed: trimmedName,
                    tags: existingTags,
                    in: context,
                    mode: effectiveSmartTaggingMode
                ) {
                    resolvedExistingTagIDs = [suggestion.tag.id]
                    resolvedTagDisplayNames = [suggestion.tag.name]
                    suggestedTagName = suggestion.tag.name
                }
            }

            var resolvedCategory = item.category
            var wasCategoryInferred = false
            if resolvedCategory == nil && !trimmedName.isEmpty {
                if let inferred = try inferredCategory(forName: trimmedName, tagID: resolvedExistingTagIDs.first) {
                    resolvedCategory = inferred
                    wasCategoryInferred = true
                } else {
                    itemIssues.append("Category is required (Needs, Wants, or Savings) because Syl has no prior history for '\(trimmedName)'.")
                }
            }

            if !itemIssues.isEmpty {
                for message in itemIssues {
                    issues.append(ExpenseBatchIssue(index: index, name: trimmedName, message: message))
                }
                continue
            }

            guard let amount = validatedAmount, let category = resolvedCategory else { continue }
            staged.append(StagedExpense(
                id: item.id ?? UUID(),
                name: trimmedName,
                amount: amount,
                category: category,
                date: item.date,
                existingTagIDs: resolvedExistingTagIDs,
                newTagKeys: resolvedNewTagKeys,
                displayTagNames: resolvedTagDisplayNames.sorted {
                    $0.localizedStandardCompare($1) == .orderedAscending
                },
                note: item.note.trimmingCharacters(in: .whitespacesAndNewlines),
                inferredCategory: wasCategoryInferred,
                suggestedTagName: suggestedTagName
            ))
        }

        if !issues.isEmpty {
            throw ExpenseBatchError.validationFailed(issues)
        }

        let createdTagNames = pendingNewTagOrder.compactMap { pendingNewTags[$0] }

        if options.dryRun || staged.isEmpty {
            let addedItems = staged.map { item in
                ExpenseBatchAddedItem(
                    expense: ExpenseRecord(
                        id: item.id,
                        name: item.name,
                        amount: item.amount,
                        category: item.category.rawValue,
                        date: item.date,
                        tags: item.displayTagNames,
                        tagIDs: item.existingTagIDs,
                        note: item.note,
                        isRecurring: false
                    ),
                    inferredCategory: item.inferredCategory,
                    suggestedTagName: item.suggestedTagName
                )
            }
            return ExpenseBatchResult(
                dryRun: options.dryRun,
                currencyCode: validatedLedgerCurrency,
                added: addedItems,
                skipped: skipped,
                createdTags: createdTagNames,
                totalAddedAmount: addedItems.reduce(0) { $0 + $1.expense.amount }
            )
        }

        let (persistedAdded, extraSkipped, actualCreatedTags) = try isolatedWrite(save: save) { writeContext -> ([ExpenseBatchAddedItem], [ExpenseBatchSkippedItem], [String]) in
            // Re-check explicit IDs inside the write context in case an interleaved CloudKit sync added one.
            let stagedIDs = staged.map(\.id)
            let alreadyPersistedIDs = Set(try writeContext.fetch(FetchDescriptor<Expense>(
                predicate: #Predicate { stagedIDs.contains($0.id) }
            )).map(\.id))

            let neededExistingTagIDs = Array(Set(staged.flatMap(\.existingTagIDs)))
            let fetchedTags = try Self.tags(withIDs: neededExistingTagIDs, in: writeContext)
            let writeTagsByID = Dictionary(uniqueKeysWithValues: fetchedTags.map { ($0.id, $0) })

            var writeNewTagsByKey: [String: ExpenseTag] = [:]
            var createdNames: [String] = []
            for key in pendingNewTagOrder {
                guard let displayName = pendingNewTags[key] else { continue }
                let newTag = ExpenseTag(name: displayName, uiColor: .systemGray, emoji: "", symbolName: "tag")
                writeContext.insert(newTag)
                writeNewTagsByKey[key] = newTag
                createdNames.append(displayName)
            }

            var addedItems: [ExpenseBatchAddedItem] = []
            var concurrentSkipped: [ExpenseBatchSkippedItem] = []

            for item in staged {
                if alreadyPersistedIDs.contains(item.id) {
                    concurrentSkipped.append(ExpenseBatchSkippedItem(
                        id: item.id,
                        name: item.name,
                        reason: "An expense with this ID already exists in Syl."
                    ))
                    continue
                }
                let attachedTags = item.existingTagIDs.compactMap { writeTagsByID[$0] }
                    + item.newTagKeys.compactMap { writeNewTagsByKey[$0] }
                let expense = Expense(
                    name: item.name,
                    amount: item.amount,
                    category: item.category,
                    date: item.date,
                    tags: attachedTags,
                    note: item.note
                )
                expense.id = item.id
                writeContext.insert(expense)
                addedItems.append(ExpenseBatchAddedItem(
                    expense: ExpenseRecord(expense: expense),
                    inferredCategory: item.inferredCategory,
                    suggestedTagName: item.suggestedTagName
                ))
            }

            return (addedItems, concurrentSkipped, createdNames)
        }

        return ExpenseBatchResult(
            dryRun: false,
            currencyCode: validatedLedgerCurrency,
            added: persistedAdded,
            skipped: skipped + extraSkipped,
            createdTags: actualCreatedTags,
            totalAddedAmount: persistedAdded.reduce(0) { $0 + $1.expense.amount }
        )
    }
}
