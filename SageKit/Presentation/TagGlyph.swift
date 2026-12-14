import SwiftUI

public enum TagGlyph: Hashable {
    case emoji(String)
    case symbol(String)

    // These accessors avoid exhaustive switches over a non-frozen enum outside SageKit.
    public var emojiValue: String? {
        if case .emoji(let value) = self { return value }
        return nil
    }

    public var symbolValue: String? {
        if case .symbol(let value) = self { return value }
        return nil
    }
}

public extension ExpenseTag {
    /// A synced symbol may require a newer OS, so fall back to the saved emoji.
    var glyph: TagGlyph {
        if let symbolName, UIImage(systemName: symbolName) != nil {
            return .symbol(symbolName)
        }
        return .emoji(emoji)
    }
}

public struct TagGlyphView: View {
    private let glyph: TagGlyph

    public init(_ glyph: TagGlyph) {
        self.glyph = glyph
    }

    public init(tag: ExpenseTag) {
        self.glyph = tag.glyph
    }

    public var body: some View {
        switch glyph {
        case .emoji(let emoji):
            Text(emoji)
        case .symbol(let name):
            Image(systemName: name)
        }
    }
}

/// UIKit menus drop images interpolated into `Text` but preserve `Label` icons.
public struct TagMenuLabel: View {
    private let expenseTag: ExpenseTag

    public init(tag: ExpenseTag) {
        self.expenseTag = tag
    }

    public var body: some View {
        switch expenseTag.glyph {
        case .emoji(let emoji):
            Text("\(emoji) \(expenseTag.name)")
        case .symbol(let symbolName):
            Label(expenseTag.name, systemImage: symbolName)
        }
    }
}

public extension Text {
    /// Interpolation keeps the symbol on the same baseline as the name.
    init(glyph: TagGlyph, name: String) {
        switch glyph {
        case .emoji(let emoji):
            self.init("\(emoji) \(name)")
        case .symbol(let symbolName):
            self.init("\(Image(systemName: symbolName)) \(name)")
        }
    }
}
