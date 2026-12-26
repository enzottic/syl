import Foundation

extension String {
    /// One line, without the invisible characters that can display later text, such as an amount, in another order.
    public var plainText: String {
        let reordering: [ClosedRange<Unicode.Scalar>] = ["\u{202A}"..."\u{202E}", "\u{2066}"..."\u{2069}"]
        let visible = unicodeScalars.filter { scalar in !reordering.contains { $0.contains(scalar) } }
        let line = String(String.UnicodeScalarView(visible)).split(whereSeparator: \.isNewline).joined(separator: " ")
        return line.isEmpty ? "–" : line
    }
}
