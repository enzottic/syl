import Foundation
import SwiftData

@MainActor
public final class ExpenseStore {
    /// Reuse the process-local container, with a fresh context for each widget timeline.
    public static var shared: ExpenseStore? {
        guard case let .success(container) = SageModelContainer.shared else { return nil }
        return ExpenseStore(context: ModelContext(container))
    }

    let context: ModelContext
    // A container's main context doesn't keep its owning container alive.
    let modelContainer: ModelContainer
    let preferences: UserDefaults
    private let isUnavailable: Bool

    /// Registered for App Intents when the store can't open, so Siri reports an error
    /// instead of crashing on an unresolved dependency.
    public static func unavailable() throws -> ExpenseStore {
        let container = try SageModelContainer.make(for: .previewEmpty)
        return ExpenseStore(context: container.mainContext, isUnavailable: true)
    }

    func requireAvailable() throws {
        if isUnavailable { throw StoreError.unavailable }
    }

    public convenience init(modelContainer: ModelContainer, preferences: UserDefaults = SagePreferences.defaults) {
        self.init(context: modelContainer.mainContext, preferences: preferences)
    }

    init(context: ModelContext, preferences: UserDefaults = SagePreferences.defaults, isUnavailable: Bool = false) {
        self.context = context
        self.modelContainer = context.container
        self.preferences = preferences
        self.isUnavailable = isUnavailable
    }

    public func addExpense(_ expense: Expense) {
        context.insert(expense)
    }

    func addExpenseAndSave(
        _ expense: Expense,
        tagIDs: [UUID],
        save: (ModelContext) throws -> Void = { try $0.save() }
    ) throws -> ExpenseEntity {
        try isolatedWrite(save: save) { writeContext in
            expense.tags = try Self.tags(withIDs: tagIDs, in: writeContext)
            writeContext.insert(expense)
            return expense.entity
        }
    }

    func updateExpenseAndSave(
        id: UUID,
        save: (ModelContext) throws -> Void = { try $0.save() },
        change: (Expense, ModelContext) throws -> Void
    ) throws -> ExpenseEntity {
        try isolatedWrite(save: save) { writeContext in
            let expense = try Self.expense(withID: id, in: writeContext)
            try change(expense, writeContext)
            expense.markUserEdited()
            return expense.entity
        }
    }

    /// Missing or duplicated tags after sync must fail the write, not change the selection.
    static func tags(withIDs ids: [UUID], in context: ModelContext) throws -> [ExpenseTag] {
        guard !ids.isEmpty else { return [] }
        let tags = try context.fetch(FetchDescriptor<ExpenseTag>(
            predicate: #Predicate { ids.contains($0.id) }
        ))
        let matches = Dictionary(grouping: tags, by: \.id)
        var seen = Set<UUID>()
        return try ids.compactMap { id in
            guard seen.insert(id).inserted else { return nil }
            guard let group = matches[id], let tag = group.first else { throw WriteError.missingTag(id) }
            guard group.count == 1 else { throw WriteError.ambiguousTag(id) }
            return tag
        }
    }

    public enum StoreError: LocalizedError, Equatable {
        case unavailable

        public var errorDescription: String? {
            switch self {
            case .unavailable: "Syl can't open your data right now. Open Syl to see what happened."
            }
        }
    }

    public enum WriteError: LocalizedError, Equatable {
        case expenseNotFound
        case recurringRuleNotFound
        case missingTag(UUID)
        case ambiguousTag(UUID)

        public var errorDescription: String? {
            switch self {
            case .expenseNotFound: "That expense no longer exists in Syl."
            case .recurringRuleNotFound: "The recurring rule no longer exists. Save again to update just this expense."
            case .missingTag: "A selected tag is no longer available. Review your tags and try again."
            case .ambiguousTag: "More than one saved tag has the same identity. Review your tags and try again."
            }
        }
    }

    /// Each operation commits or rolls back only its own edits.
    func isolatedWrite<Result>(
        save: (ModelContext) throws -> Void,
        _ body: (ModelContext) throws -> Result
    ) throws -> Result {
        try requireAvailable()
        let writeContext = ModelContext(modelContainer)
        writeContext.autosaveEnabled = false
        do {
            let result = try body(writeContext)
            try save(writeContext)
            return result
        } catch {
            writeContext.rollback()
            throw error
        }
    }

    private static func expense(withID id: UUID, in context: ModelContext) throws -> Expense {
        let matches = try context.fetch(FetchDescriptor<Expense>(predicate: #Predicate { $0.id == id }))
        guard let expense = matches.first else { throw WriteError.expenseNotFound }
        return expense
    }

    /// The newest same-name expense's category, otherwise the one most used with `tagID`.
    public func inferredCategory(forName name: String, tagID: UUID?) throws -> ExpenseCategory? {
        try requireAvailable()
        if let match = try ExpenseSuggestionHistory.newestMatch(for: name, in: context) {
            return match.category
        }

        guard let tagID,
              let tag = try context.fetch(FetchDescriptor<ExpenseTag>(predicate: #Predicate { $0.id == tagID })).first
        else { return nil }
        let counts = Dictionary(grouping: tag.taggedExpenses ?? [], by: \.category).mapValues(\.count)
        // Ties go to the earlier category, keeping the result stable.
        return ExpenseCategory.allCases
            .filter { counts[$0] != nil }
            .max { counts[$0]! < counts[$1]! }
    }

    public func fetchExpenses(for month: Date? = nil) throws -> [Expense] {
        try requireAvailable()
        let descriptor: FetchDescriptor<Expense>
        if let month {
            descriptor = ExpenseFetchDescriptors.month(month)
        } else {
            descriptor = FetchDescriptor<Expense>(sortBy: [SortDescriptor(\Expense.date, order: .reverse)])
        }
        
        return try context.fetch(descriptor)
    }

    public func fetchExpenses(with ids: [UUID]) throws -> [Expense] {
        try requireAvailable()
        let descriptor = FetchDescriptor<Expense>(
            predicate: #Predicate { ids.contains($0.id) }
        )
        return try context.fetch(descriptor)
    }

    public func fetchAllTags() throws -> [ExpenseTag] {
        try requireAvailable()
        return try context.fetch(FetchDescriptor<ExpenseTag>(sortBy: [SortDescriptor(\.name)]))
    }

    public func fetchRecentExpenses(limit: Int = 10) throws -> [Expense] {
        try requireAvailable()
        var descriptor = FetchDescriptor<Expense>(
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = limit
        
        return try context.fetch(descriptor)
    }

    public func fetchExpenses(from startDate: Date, to endDate: Date) throws -> [Expense] {
        try requireAvailable()
        return try context.fetch(ExpenseFetchDescriptors.range(start: startDate, end: endDate))
    }

    public func fetchRecurringRules() throws -> [RecurringExpenseRule] {
        try requireAvailable()
        return try context.fetch(FetchDescriptor<RecurringExpenseRule>())
    }

    /// Includes generated expenses whose date was later moved out of the interval.
    public func fetchRecurringExpenses(scheduledIn interval: DateInterval) throws -> [Expense] {
        try requireAvailable()
        return try context.fetch(ExpenseFetchDescriptors.recurringScheduled(in: interval))
    }

    public func earliestExpenseDate() throws -> Date? {
        try requireAvailable()
        return try context.fetch(StatsExpenseFetchDescriptors.earliest(category: nil, tagID: nil)).first?.date
    }

    public struct MonthlySnapshot {
        public let spent: SpendingTotals
        public let budget: MonthlyBudget
        public let recentExpenses: [ExpenseSnapshot]

        public init(spent: SpendingTotals, budget: MonthlyBudget, recentExpenses: [ExpenseSnapshot] = []) {
            self.spent = spent
            self.budget = budget
            self.recentExpenses = recentExpenses
        }

        public func status(for category: ExpenseCategory?) -> BudgetStatus {
            BudgetStatus(spent: spent[category], budget: budget.amount(for: category), goal: category?.budgetGoal ?? .limit)
        }
    }

    public func monthlySnapshot(for month: Date = .now, calendar: Calendar = .current) throws -> MonthlySnapshot {
        try requireAvailable()
        let expenses = try context.fetch(ExpenseFetchDescriptors.month(month, calendar: calendar))
        let recentExpenses = expenses.prefix(5).map {
            ExpenseSnapshot(id: $0.id, name: $0.name, amount: $0.amount, category: $0.category, date: $0.date)
        }
        return MonthlySnapshot(spent: SpendingTotals(expenses), budget: MonthlyBudget(defaults: preferences),
                               recentExpenses: recentExpenses)
    }

    public func deleteExpense(_ expense: Expense) {
        context.delete(expense)
    }

    /// Keeps a recurring expense's rule; deleting the rule is a separate, in-app decision.
    func deleteExpenseAndSave(id: UUID, save: (ModelContext) throws -> Void = { try $0.save() }) throws {
        try isolatedWrite(save: save) { writeContext in
            writeContext.delete(try Self.expense(withID: id, in: writeContext))
        }
    }

    public func save() throws {
        try requireAvailable()
        try context.save()
    }
}

extension ModelContext {
    /// An agent, a widget, or iCloud can delete an expense that a screen is still showing.
    /// Saving edits to that expense succeeds without storing anything.
    public func stillContains(_ expense: Expense) throws -> Bool {
        let id = expense.persistentModelID
        return try fetchCount(FetchDescriptor<Expense>(predicate: #Predicate { $0.persistentModelID == id })) > 0
    }
}
