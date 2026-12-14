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

public struct LedgerTagSummary: Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let emoji: String
    public let symbolName: String?
    public let isHiddenFromExpenseEntry: Bool
    public let budget: Double?
}

public struct LedgerCategorySummary: Codable, Equatable, Sendable {
    public let name: String
    public let description: String
    public let monthlyBudget: Double
    public let monthlySpent: Double
    public let monthlyRemaining: Double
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
}

extension ExpenseStore {
    public func ledgerContext(
        currencyCode: String, recentLimit: Int = 20, month: Date = .now
    ) throws -> LedgerContextSnapshot {
        try requireAvailable()
        guard LedgerCurrency.validatedCode(currencyCode) != nil else {
            throw ExpenseBatchError.invalidCurrency(currencyCode)
        }
        let tags = try fetchAllTags().map { tag in
            LedgerTagSummary(id: tag.id, name: tag.name, emoji: tag.emoji, symbolName: tag.symbolName,
                             isHiddenFromExpenseEntry: tag.isHiddenFromExpenseEntry, budget: tag.budget)
        }
        let recent = recentLimit > 0
            ? try fetchRecentExpenses(limit: min(100, recentLimit)).map { ExpenseRecord(expense: $0) }
            : []
        let snapshot = try monthlySnapshot(for: month)
        let categories = ExpenseCategory.allCases.map { category in
            let budget = snapshot.budget.amount(for: category)
            let spent = snapshot.spent[category]
            return LedgerCategorySummary(name: category.rawValue, description: category.description,
                                         monthlyBudget: budget, monthlySpent: spent, monthlyRemaining: budget - spent)
        }
        return LedgerContextSnapshot(
            currencyCode: currencyCode, fractionDigits: LedgerCurrency.fractionDigits(for: currencyCode),
            monthlyIncome: snapshot.budget.income, totalBudget: snapshot.budget.amount(for: nil),
            totalSpentThisMonth: snapshot.spent.total, categories: categories, tags: tags, recentExpenses: recent
        )
    }
}

#if canImport(AppIntents, _version: 301.2)
@available(iOS 27.3, *)
extension GetLedgerContextIntent: ToolIntent { }
#endif
