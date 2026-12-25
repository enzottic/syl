import Foundation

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
    private let baseline: Snapshot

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

    public mutating func applySuggestedTag(_ tag: ExpenseTag) {
        tags = [tag]
        suggestedTagID = tag.id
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
        let tagIDs: Set<UUID>
        let note: String
        let isRecurring: Bool
        let recurrenceFrequency: RecurrenceFrequency
    }
}
