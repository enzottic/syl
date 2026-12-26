import Foundation
import SwiftData

/// Copying an expense never carries over its identity or recurrence linkage.
@MainActor
public struct ExpenseEntryDraft {
    public var name: String {
        didSet {
            guard name != oldValue, let suggestedTagID else { return }
            self.suggestedTagID = nil
            if tags.map(\.id) == [suggestedTagID] { tags = [] }
        }
    }
    public var amount: Double?
    public var category: ExpenseCategory
    public var date: Date
    public var tags: [ExpenseTag] {
        didSet {
            guard let suggestedTagID, !tags.contains(where: { $0.id == suggestedTagID }) else { return }
            self.suggestedTagID = nil
            declinedSuggestionName = name
        }
    }
    public var note: String
    public var isRecurring: Bool
    public var recurrenceFrequency: RecurrenceFrequency

    /// A tag chosen from the current name. It doesn't describe the expense once the name changes.
    private var suggestedTagID: UUID?
    private var declinedSuggestionName: String?
    private var baseline: Snapshot

    public init(expense: Expense? = nil, now: Date = .now) {
        self.init(
            name: expense?.name ?? "", amount: expense?.amount, category: expense?.category ?? .needs,
            date: expense?.date ?? now, tags: expense?.tags ?? [], note: expense?.note ?? "", frequency: nil
        )
    }

    public init(rule: RecurringExpenseRule) {
        self.init(name: rule.name, amount: rule.amount, category: rule.category, date: rule.startDate,
                  tags: rule.tags ?? [], note: rule.note, frequency: rule.frequency)
    }

    /// Everything but the amount, which depends on the share someone picks.
    public init(split: ExpenseSplit, store: ExpenseStore, calendar: Calendar = .current) {
        let name = split.name.plainText
        let category = try? store.inferredCategory(forName: name, tagID: nil)
        self.init(name: name, amount: nil, category: category ?? .needs, date: split.day.date(in: calendar),
                  tags: [], note: "", frequency: nil)
    }

    private init(name: String, amount: Double?, category: ExpenseCategory, date: Date,
                 tags: [ExpenseTag], note: String, frequency: RecurrenceFrequency?) {
        self.name = name
        self.amount = amount
        self.category = category
        self.date = date
        self.tags = tags
        self.note = note
        isRecurring = frequency != nil
        recurrenceFrequency = frequency ?? .monthly
        baseline = Snapshot(name: name, amount: amount, category: category, date: date,
                            tagIDs: Set(tags.map(\.id)), note: note, isRecurring: isRecurring,
                            recurrenceFrequency: recurrenceFrequency)
    }

    /// Writes only the edited fields, so changes made elsewhere since this draft was created survive.
    func applyEdits(to expense: Expense, amount: Double, in context: ModelContext) throws {
        if name != baseline.name { expense.name = name.trimmingCharacters(in: .whitespacesAndNewlines) }
        if amount != baseline.amount { expense.amount = amount }
        if category != baseline.category { expense.category = category }
        if date != baseline.date { expense.date = date }
        if note != baseline.note { expense.note = note }
        if Set(tags.map(\.id)) != baseline.tagIDs {
            expense.tags = try ExpenseStore.tags(withIDs: tags.map(\.id), in: context)
        }
    }

    /// Reordering or renaming tags isn't an expense edit; changing the selected IDs is.
    public var hasChanges: Bool {
        Snapshot(
            name: name, amount: amount, category: category, date: date,
            tagIDs: Set(tags.map(\.id)), note: note, isRecurring: isRecurring,
            recurrenceFrequency: recurrenceFrequency
        ) != baseline
    }

    /// Removing a suggested tag is an answer, until the name changes.
    public var acceptsTagSuggestion: Bool { tags.isEmpty && name != declinedSuggestionName }

    /// False while the category and tags are only suggestions.
    public var hasChosenCategoryOrTags: Bool {
        category != baseline.category || !(tags.isEmpty || tags.map(\.id) == [suggestedTagID])
    }

    public mutating func applySuggestedTag(_ tag: ExpenseTag) {
        tags = [tag]
        suggestedTagID = tag.id
    }

    /// Deleting a tag already removes it from saved expenses, so dropping it here isn't an edit.
    public mutating func dropDeletedTags(keeping savedTags: [ExpenseTag]) {
        let savedIDs = Set(savedTags.map(\.id))
        baseline.tagIDs.formIntersection(savedIDs)
        guard !tags.allSatisfy({ savedIDs.contains($0.id) }) else { return }
        suggestedTagID = nil
        tags.removeAll { !savedIDs.contains($0.id) }
    }

    /// An edit may preserve an existing amount recorded with another currency's precision.
    @discardableResult
    public func validate(currencyCode: String, preserving originalAmount: Double? = nil) throws -> Double {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ValidationError.missingName
        }
        guard let amount,
              amount == originalAmount || MonetaryAmount.isValid(amount, currencyCode: currencyCode, requiresPositive: isRecurring) else {
            throw ValidationError.invalidAmount
        }
        // Recurrence keys require a finite date representable at CloudKit's millisecond precision.
        guard date.timeIntervalSinceReferenceDate.isFinite,
              !isRecurring || RecurringExpenseOccurrence.safeMilliseconds(date) != nil else {
            throw ValidationError.invalidDate
        }
        return amount
    }

    public nonisolated enum ValidationError: LocalizedError, Equatable {
        case missingName
        case invalidAmount
        case invalidDate

        public var errorDescription: String? {
            switch self {
            case .missingName:
                "Please enter an expense name"
            case .invalidAmount:
                MonetaryAmount.validationMessage
            case .invalidDate:
                "Please enter a valid expense date"
            }
        }
    }

    private struct Snapshot: Equatable {
        let name: String
        let amount: Double?
        let category: ExpenseCategory
        let date: Date
        var tagIDs: Set<UUID>
        let note: String
        let isRecurring: Bool
        let recurrenceFrequency: RecurrenceFrequency
    }
}
