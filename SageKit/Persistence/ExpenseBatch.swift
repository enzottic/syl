import Foundation
import SwiftData
import SwiftUI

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
        id: UUID? = nil, name: String, amount: Decimal, category: ExpenseCategory? = nil,
        date: Date = .now, tagIDs: [UUID] = [], tagNames: [String] = [], note: String = ""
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
    public var expectedCurrencyCode: String?
    public var createMissingTags: Bool
    public var useSmartTagging: Bool
    public var smartTaggingMode: SmartTaggingMode?
    public var dryRun: Bool

    public init(
        expectedCurrencyCode: String? = nil, createMissingTags: Bool = false,
        useSmartTagging: Bool = true, smartTaggingMode: SmartTaggingMode? = nil, dryRun: Bool = false
    ) {
        self.expectedCurrencyCode = expectedCurrencyCode
        self.createMissingTags = createMissingTags
        self.useSmartTagging = useSmartTagging
        self.smartTaggingMode = smartTaggingMode
        self.dryRun = dryRun
    }
}

// MARK: - Shortcuts results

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
}

extension ExpenseRecord {
    @MainActor
    public init(expense: Expense) {
        let tags = (expense.tags ?? []).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        self.init(id: expense.id, name: expense.name, amount: expense.amount, category: expense.category.rawValue,
                  date: expense.date, tags: tags.map(\.name), tagIDs: tags.map(\.id), note: expense.note,
                  isRecurring: expense.recurringExpenseId != nil)
    }
}

public struct ExpenseBatchAddedItem: Codable, Equatable, Sendable {
    public let expense: ExpenseRecord
    public let inferredCategory: Bool
    public let suggestedTagName: String?
}

public struct ExpenseBatchSkippedItem: Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let reason: String

    init(id: UUID, name: String) {
        self.id = id
        self.name = name.isEmpty ? id.uuidString : name
        reason = "An expense with this ID already exists in Syl."
    }
}

public struct ExpenseBatchResult: Codable, Equatable, Sendable {
    public let dryRun: Bool
    public let currencyCode: String
    public let added: [ExpenseBatchAddedItem]
    public let skipped: [ExpenseBatchSkippedItem]
    public let createdTags: [String]
    public let totalAddedAmount: Double

    init(dryRun: Bool, currencyCode: String, added: [ExpenseBatchAddedItem],
         skipped: [ExpenseBatchSkippedItem], createdTags: [String]) {
        self.dryRun = dryRun
        self.currencyCode = currencyCode
        self.added = added
        self.skipped = skipped
        self.createdTags = createdTags
        totalAddedAmount = added.reduce(0) { $0 + $1.expense.amount }
    }
}

public struct ExpenseBatchIssue: Error, Codable, Equatable, Sendable {
    public let index: Int
    public let name: String
    public let message: String
}

public enum ExpenseBatchError: LocalizedError, Equatable, Sendable {
    case emptyBatch
    case tooManyItems(max: Int)
    case invalidCurrency(String)
    case currencyMismatch(expected: String, actual: String)
    case ambiguousTagName(String)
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
        case .ambiguousTagName(let name):
            return "More than one saved tag matches '\(name)'. Use a tag ID instead."
        case .validationFailed(let issues):
            let lines = issues.map { issue in
                let name = issue.name.isEmpty ? "" : " ('\(issue.name)')"
                return "item #\(issue.index + 1)\(name): \(issue.message)"
            }
            return "Could not add batch:\n" + lines.joined(separator: "\n")
        }
    }
}

// MARK: - Preparation

/// No live SwiftData objects cross the confirmation prompt. An absent tag ID
/// means the user explicitly allowed creation of that name.
struct ExpenseBatchPlan {
    struct Tag: Hashable {
        let id: UUID?
        let name: String
    }

    struct Entry {
        let id: UUID
        let name: String
        let amount: Double
        let category: ExpenseCategory
        let date: Date
        let tags: [Tag]
        let note: String
        let inferredCategory: Bool
        let suggestedTagName: String?

        func result(_ expense: ExpenseRecord) -> ExpenseBatchAddedItem {
            ExpenseBatchAddedItem(expense: expense, inferredCategory: inferredCategory, suggestedTagName: suggestedTagName)
        }
    }

    let currencyCode: String
    let entries: [Entry]
    let skipped: [ExpenseBatchSkippedItem]

    var preview: ExpenseBatchResult {
        var seen = Set<String>()
        let newNames = entries.flatMap(\.tags).filter { $0.id == nil && seen.insert($0.name).inserted }.map(\.name)
        let added = entries.map { entry in
            let tags = entry.tags.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            return entry.result(ExpenseRecord(
                id: entry.id, name: entry.name, amount: entry.amount, category: entry.category.rawValue,
                date: entry.date, tags: tags.map(\.name), tagIDs: tags.compactMap(\.id),
                note: entry.note, isRecurring: false
            ))
        }
        return ExpenseBatchResult(dryRun: true, currencyCode: currencyCode, added: added, skipped: skipped, createdTags: newNames)
    }
}

@MainActor
private struct BatchTags {
    let byID: [UUID: [ExpenseTag]]
    let byName: [String: [ExpenseTag]]
    private var proposedNames: [String: String] = [:]

    init(_ tags: [ExpenseTag]) {
        byID = Dictionary(grouping: tags, by: \.id)
        byName = Dictionary(grouping: tags) { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    }

    mutating func resolve(_ item: ExpenseBatchItem, createMissing: Bool, issues: inout [String]) -> [ExpenseBatchPlan.Tag] {
        var tags: [ExpenseBatchPlan.Tag] = []
        for id in item.tagIDs {
            guard let matches = byID[id], let tag = matches.first else {
                issues.append("Unknown tag ID '\(id)'.")
                continue
            }
            if matches.count == 1 { tags.append(.init(id: id, name: tag.name)) }
            else { issues.append("Ambiguous tag ID '\(id)'.") }
        }
        for name in item.tagNames.map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }) where !name.isEmpty {
            let key = name.lowercased()
            let matches = byName[key] ?? []
            if matches.count > 1 {
                issues.append(ExpenseBatchError.ambiguousTagName(name).localizedDescription)
            } else if let tag = matches.first {
                tags.append(.init(id: tag.id, name: tag.name))
            } else if createMissing {
                let displayName = proposedNames[key] ?? name
                proposedNames[key] = displayName
                tags.append(.init(id: nil, name: displayName))
            } else {
                issues.append("Unknown tag '\(name)'. Enable Create Missing Tags to create it.")
            }
        }
        var seen = Set<ExpenseBatchPlan.Tag>()
        return tags.filter { seen.insert($0).inserted }
    }
}

extension ExpenseStore {
    public func addExpensesAndSave(
        _ items: [ExpenseBatchItem], currencyCode: String, options: ExpenseBatchOptions = .init(),
        save: (ModelContext) throws -> Void = { try $0.save() }
    ) async throws -> ExpenseBatchResult {
        let batch = try await prepareBatch(items, currencyCode: currencyCode, options: options)
        return options.dryRun ? batch.preview : try commit(batch, save: save)
    }

    func prepareBatch(
        _ items: [ExpenseBatchItem], currencyCode: String, options: ExpenseBatchOptions
    ) async throws -> ExpenseBatchPlan {
        try requireAvailable()
        guard !items.isEmpty else { throw ExpenseBatchError.emptyBatch }
        guard items.count <= ExpenseBatchValidation.maximumBatchSize else {
            throw ExpenseBatchError.tooManyItems(max: ExpenseBatchValidation.maximumBatchSize)
        }
        let code = try ExpenseBatchValidation.currency(currencyCode)
        if let expected = options.expectedCurrencyCode {
            let requested = try ExpenseBatchValidation.currency(expected)
            guard requested == code else { throw ExpenseBatchError.currencyMismatch(expected: code, actual: requested) }
        }

        let savedTags = try fetchAllTags()
        var tags = BatchTags(savedTags)
        let ids = items.compactMap(\.id)
        let existing = ids.isEmpty ? [] : Set(try fetchExpenses(with: ids).map(\.id))
        let mode = options.smartTaggingMode ?? SmartTaggingMode.stored(in: preferences) ?? .history
        var seen = Set<UUID>()
        var entries: [ExpenseBatchPlan.Entry] = []
        var skipped: [ExpenseBatchSkippedItem] = []
        var issues: [ExpenseBatchIssue] = []

        for (index, item) in items.enumerated() {
            try Task.checkCancellation()
            let name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if let id = item.id {
                guard seen.insert(id).inserted else {
                    issues.append(.init(index: index, name: name, message: "Duplicate id \(id) in this batch."))
                    continue
                }
                if existing.contains(id) {
                    skipped.append(.init(id: id, name: name))
                    continue
                }
            }

            var errors: [String] = []
            if name.isEmpty { errors.append("Expense name is required.") }
            let amount = MonetaryAmount.ledgerValue(item.amount, currencyCode: code)
            if amount == nil { errors.append("Invalid amount '\(item.amount)' for \(code).") }
            if RecurringExpenseOccurrence.safeMilliseconds(item.date) == nil { errors.append("Invalid expense date.") }
            var selection = tags.resolve(item, createMissing: options.createMissingTags, issues: &errors)
            guard errors.isEmpty, let amount else {
                issues += errors.map { ExpenseBatchIssue(index: index, name: name, message: $0) }
                continue
            }

            var suggestedTagName: String?
            if selection.isEmpty, options.useSmartTagging,
               let suggestion = await TagSuggestionService().suggestTag(
                   forExpenseNamed: name, tags: savedTags, in: context, mode: mode
               ) {
                selection = [.init(id: suggestion.tag.id, name: suggestion.tag.name)]
                suggestedTagName = suggestion.tag.name
            }
            guard let category = try item.category ?? inferredCategory(forName: name, tagID: selection.compactMap(\.id).first) else {
                issues.append(.init(index: index, name: name, message: "No prior history. Provide Needs, Wants, or Savings."))
                continue
            }
            entries.append(.init(
                id: item.id ?? UUID(), name: name, amount: amount, category: category, date: item.date,
                tags: selection, note: item.note.trimmingCharacters(in: .whitespacesAndNewlines),
                inferredCategory: item.category == nil, suggestedTagName: suggestedTagName
            ))
        }
        guard issues.isEmpty else { throw ExpenseBatchError.validationFailed(issues) }
        return ExpenseBatchPlan(currencyCode: code, entries: entries, skipped: skipped)
    }

    func commit(_ batch: ExpenseBatchPlan, save: (ModelContext) throws -> Void = { try $0.save() }) throws -> ExpenseBatchResult {
        try Task.checkCancellation()
        var skipped = batch.skipped
        var created: [String] = []
        var added: [ExpenseBatchAddedItem] = []
        if !batch.entries.isEmpty {
            try isolatedWrite(save: save) { writer in
                // Another import may have finished while the confirmation was open.
                let ids = batch.entries.map(\.id)
                let present = Set(try writer.fetch(FetchDescriptor<Expense>(
                    predicate: #Predicate { ids.contains($0.id) }
                )).map(\.id))
                let entries = batch.entries.filter { entry in
                    guard present.contains(entry.id) else { return true }
                    skipped.append(.init(id: entry.id, name: entry.name))
                    return false
                }
                let selections = entries.flatMap(\.tags)
                let existing = try Self.tags(withIDs: Array(Set(selections.compactMap(\.id))), in: writer)
                let byID = Dictionary(uniqueKeysWithValues: existing.map { ($0.id, $0) })
                var byName = selections.contains { $0.id == nil }
                    ? BatchTags(try writer.fetch(FetchDescriptor<ExpenseTag>())).byName : [:]

                for entry in entries {
                    let tags = try entry.tags.map { choice -> ExpenseTag in
                        if let id = choice.id {
                            guard let tag = byID[id] else { throw WriteError.missingTag(id) }
                            return tag
                        }
                        let key = choice.name.lowercased()
                        if let matches = byName[key], let tag = matches.first {
                            guard matches.count == 1 else { throw ExpenseBatchError.ambiguousTagName(choice.name) }
                            return tag
                        }
                        let tag = ExpenseTag(name: choice.name, uiColor: .systemGray, emoji: "", symbolName: "tag")
                        writer.insert(tag)
                        byName[key] = [tag]
                        created.append(choice.name)
                        return tag
                    }
                    let expense = Expense(name: entry.name, amount: entry.amount, category: entry.category,
                                          date: entry.date, tags: tags, note: entry.note)
                    expense.id = entry.id
                    writer.insert(expense)
                    added.append(entry.result(ExpenseRecord(expense: expense)))
                }
            }
        }
        return ExpenseBatchResult(dryRun: false, currencyCode: batch.currencyCode, added: added,
                                  skipped: skipped, createdTags: created)
    }
}

public enum ExpenseBatchValidation {
    public static let maximumBatchSize = 500

    static func currency(_ raw: String) throws -> String {
        guard let code = LedgerCurrency.validatedCode(raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()) else {
            throw ExpenseBatchError.invalidCurrency(raw)
        }
        return code
    }

    public static func parseCategory(_ raw: String) -> ExpenseCategory? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return ExpenseCategory.allCases.first { $0.rawValue.caseInsensitiveCompare(value) == .orderedSame }
    }

    public static func parseDate(_ raw: String, calendar: Calendar = .current) -> Date? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = value.prefix(10).split(separator: "-")
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        // ISO dates are Gregorian. Use local noon for a day without a time or offset.
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let components = DateComponents(year: year, month: month, day: day, hour: 12)
        guard components.isValidDate(in: gregorian) else { return nil }
        if value.count == 10 { return gregorian.date(from: components) }
        // Foundation rolls 25:00 into the next day, so check the ranges here. Agents often leave out the seconds or the offset. A time without an offset is local, like a bare day.
        guard let match = value.wholeMatch(of: /(.{10}T(?:[01]\d|2[0-3]):[0-5]\d)(:[0-5]\d(?:\.\d+)?)?(Z|[+-]\d{2}:?\d{2})?/) else { return nil }
        let time = "\(match.1)\(match.2 ?? ":00")"
        guard let offset = match.3 else {
            return time.wholeMatch(of: Date.ISO8601FormatStyle(timeZone: calendar.timeZone)
                .year().month().day().time(includingFractionalSeconds: time.contains(".")))?.output
        }
        return "\(time)\(offset)".wholeMatch(of: Date.ISO8601FormatStyle())?.output
    }
}
