import Foundation
import OSLog
import SwiftData
#if canImport(FoundationModels)
import FoundationModels
#endif

public final class TagSuggestionService {
    public init() {}

    public static var isAIAvailable: Bool {
        #if canImport(FoundationModels)
        return SystemLanguageModel.default.isAvailable
        #else
        return false
        #endif
    }

    #if canImport(FoundationModels)
    @Generable(description: "A tag suggestion for an expense")
    struct TagSuggestion {
        @Guide(description: "The name of the most appropriate tag from the provided list, exactly as written in the list")
        var tagName: String
    }
    #endif

    @MainActor
    public func suggestTag(
        forExpenseNamed name: String,
        tags: [ExpenseTag],
        in context: ModelContext,
        mode: SmartTaggingMode
    ) async -> (tag: ExpenseTag, source: SuggestionSource)? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard mode != .none, !trimmed.isEmpty else { return nil }
        let eligible = tags.filter { !$0.isDeleted && !$0.isHiddenFromExpenseEntry }
        guard !eligible.isEmpty else { return nil }

        if mode == .history || mode == .both {
            do {
                let match = try ExpenseSuggestionHistory.newestMatch(for: trimmed, requiringTag: true, in: context)
                if let name = match?.tags?.first?.name,
                   let tag = eligible.first(where: { $0.name.lowercased() == name.lowercased() }) {
                    return (tag, .history)
                }
            } catch {
                Logger().error("Unable to load tag history: \(error.localizedDescription, privacy: .private)")
            }
        }

        #if canImport(FoundationModels)
        if mode == .ai || mode == .both,
           let name = await suggestTagWithAI(trimmed, eligible.map(\.name)), !Task.isCancelled,
           let tag = eligible.first(where: { !$0.isDeleted && !$0.isHiddenFromExpenseEntry && $0.name == name }) {
            return (tag, .ai)
        }
        #endif
        return nil
    }

    #if canImport(FoundationModels)
    private func suggestTagWithAI(
        _ expenseName: String,
        _ tagNames: [String]
    ) async -> String? {
        let model = SystemLanguageModel.default
        guard model.isAvailable else { return nil }

        let tagList = tagNames.joined(separator: ", ")
        let instructions = Instructions("""
            You are a tag classifier for a personal expense tracker. \
            Given an expense name, pick the single most appropriate tag from the provided list. \
            You MUST respond with exactly one tag name from the list, spelled exactly as provided. \
            If none fit well, respond with "Other".
            """)

        let session = LanguageModelSession(instructions: instructions)
        let prompt = "Expense: \"\(expenseName)\". Available tags: \(tagList)."

        do {
            let response = try await session.respond(to: prompt, generating: TagSuggestion.self)
            let suggested = response.content.tagName.trimmingCharacters(in: .whitespacesAndNewlines)
            return tagNames.first { $0.lowercased() == suggested.lowercased() }
        } catch {
            if !Task.isCancelled {
                Logger().error("Unable to suggest a tag: \(error.localizedDescription, privacy: .private)")
            }
            return nil
        }
    }
    #endif
}

public enum SuggestionSource: Sendable {
    case history
    case ai
}
