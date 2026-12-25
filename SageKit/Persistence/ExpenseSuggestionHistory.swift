import Foundation
import SwiftData

/// Searches persisted names in date order without materializing the entire ledger.
@MainActor
public enum ExpenseSuggestionHistory {
    private static let pageSize = 32

    public static func recentDistinctMatches(
        for name: String,
        limit: Int,
        in context: ModelContext
    ) throws -> [Expense] {
        try matches(for: name, limit: limit, in: context) { expense, query in
            expense.name.localizedCaseInsensitiveContains(query)
        }
    }

    static func newestMatch(for name: String, requiringTag: Bool = false, in context: ModelContext) throws -> Expense? {
        try matches(for: name, limit: 1, in: context) { expense, query in
            if requiringTag {
                return expense.trimmedName.lowercased() == query.lowercased() && expense.tags?.first != nil
            }
            return expense.trimmedName.compare(query, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }.first
    }

    private static func matches(
        for name: String, limit: Int, in context: ModelContext, including: (Expense, String) -> Bool
    ) throws -> [Expense] {
        let query = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, limit > 0 else { return [] }

        var matches: [Expense] = []
        var seenNames = Set<String>()
        var offset = 0
        while matches.count < limit {
            let page = try context.fetch(descriptor(for: query, offset: offset))
            for expense in page where including(expense, query) {
                if seenNames.insert(expense.trimmedName.lowercased()).inserted {
                    matches.append(expense)
                    if matches.count == limit { break }
                }
            }
            guard page.count == pageSize else { break }
            offset += page.count
        }
        return matches
    }

    private static func descriptor(for query: String, offset: Int) -> FetchDescriptor<Expense> {
        var descriptor = FetchDescriptor<Expense>(
            predicate: #Predicate { $0.name.localizedStandardContains(query) },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = pageSize
        descriptor.fetchOffset = offset
        return descriptor
    }
}

private extension Expense {
    /// Earlier versions saved names with the keyboard's trailing space.
    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
}
