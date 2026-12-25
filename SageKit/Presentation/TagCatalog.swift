import Foundation

public struct TagCatalogSection: Identifiable {
    public struct Entry: Identifiable, Hashable {
        public let value: String
        public let keywords: [String]
        public var id: String { value }
    }

    public let id: String
    public let title: String
    public let entries: [Entry]

    func filtered(_ isIncluded: (Entry) -> Bool) -> Self? {
        let matches = entries.filter(isIncluded)
        return matches.isEmpty ? nil : Self(id: id, title: title, entries: matches)
    }
}

public protocol TagCatalog {
    static var sections: [TagCatalogSection] { get }
    static func value(_ value: String, matches query: String) -> Bool
}

extension TagCatalog {
    typealias Section = TagCatalogSection

    public static func sections(matching query: String) -> [TagCatalogSection] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return sections }

        return sections.compactMap { section in
            section.filtered { entry in
                value(entry.value, matches: trimmed)
                    || section.title.localizedCaseInsensitiveContains(trimmed)
                    || entry.keywords.contains { $0.localizedCaseInsensitiveContains(trimmed) }
            }
        }
    }

    static func entry(_ value: String, _ keywords: String...) -> Section.Entry {
        Section.Entry(value: value, keywords: keywords)
    }
}
