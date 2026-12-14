import Foundation

/// Copying an expense never carries over its identity or recurrence linkage.
@MainActor
public struct ExpenseEntryDraft {
    public var name: String
    public var amount: Double?
    public var category: ExpenseCategory
    public var date: Date
    public var tags: [ExpenseTag]
    public var note: String
    public var isRecurring: Bool
    public var recurrenceFrequency: RecurrenceFrequency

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

    /// An edit may preserve an existing amount recorded with another currency's precision.
    @discardableResult
    public func validate(currencyCode: String, preserving originalAmount: Double? = nil) throws -> Double {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ValidationError.missingName
        }
        guard let amount,
              amount == originalAmount || MonetaryAmount.isValid(amount, currencyCode: currencyCode, requiresPositive: isRecurring) else {
            throw ValidationError.invalidAmount(currencyCode: currencyCode, requiresPositive: isRecurring)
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
        case invalidAmount(currencyCode: String, requiresPositive: Bool)
        case invalidDate

        public var errorDescription: String? {
            switch self {
            case .missingName:
                "Please enter an expense name"
            case .invalidAmount(let currencyCode, let requiresPositive):
                MonetaryAmount.validationMessage(currencyCode: currencyCode, requiresPositive: requiresPositive)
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
