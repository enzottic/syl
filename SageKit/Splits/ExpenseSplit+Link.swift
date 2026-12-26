import Foundation

/// Version 1 of the split link: `https://getsyl.app/split#` followed by unpadded base64url JSON, with a period between groups.
/// Messages cuts off a link at `#` when more than 300 letters and numbers follow without a break.
/// The details stay in the fragment, which browsers never send to the server.
extension ExpenseSplit {
    public static let maximumLinkLength = 8_000
    static let maximumLinkFractionDigits = 4
    private static let linkVersion = 1

    public enum LinkError: LocalizedError, Equatable {
        case invalid
        case needsNewerVersion
        case tooLong

        public var errorDescription: String? {
            switch self {
            case .invalid: "This isn't a valid split link."
            case .needsNewerVersion: "Update Syl to open this split link."
            case .tooLong: "This split is too long to send. Use shorter names or fewer people."
            }
        }
    }

    /// Checks only the address, not whether the details can be read.
    public static func isLink(_ url: URL) -> Bool {
        let host = url.host()?.lowercased()
        return switch url.scheme?.lowercased() {
        case "https": host == "getsyl.app" && url.path == "/split"
        case "sage", "sage-dev": host == "split"
        default: false
        }
    }

    public func link() throws -> URL {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let payload = try encoder.encode(LinkPayload(self))
            .base64EncodedString(options: [.base64URLAlphabet, .omitPaddingCharacter])
            .matches(of: /.{1,64}/).map(\.output).joined(separator: ".")
        guard let url = URL(string: "https://getsyl.app/split#\(payload)") else { throw LinkError.invalid }
        guard url.absoluteString.utf8.count <= Self.maximumLinkLength else { throw LinkError.tooLong }
        return url
    }

    public init(link url: URL) throws(LinkError) {
        guard Self.isLink(url), url.absoluteString.utf8.count <= Self.maximumLinkLength,
              let fragment = url.fragment(), let data = Self.base64URLDecoded(fragment),
              let version = try? JSONDecoder().decode(LinkVersion.self, from: data).v else { throw .invalid }
        guard version == Double(Self.linkVersion) else {
            throw version == version.rounded() ? .needsNewerVersion : .invalid
        }
        guard let payload = try? JSONDecoder().decode(LinkPayload.self, from: data),
              let split = try? payload.split() else { throw .invalid }
        self = split
    }

    private static func base64URLDecoded(_ text: String) -> Data? {
        guard text.wholeMatch(of: /[A-Za-z0-9_.-]+/) != nil else { return nil }
        let base64 = text.replacing(".", with: "").replacing("-", with: "+").replacing("_", with: "/")
        return Data(base64Encoded: base64 + String(repeating: "=", count: (4 - base64.count % 4) % 4))
    }

    private struct LinkVersion: Decodable {
        let v: Double
    }

    private struct LinkPayload: Codable {
        struct Share: Codable {
            let id: UUID
            let n: String
            let a: String
        }

        let v: Int
        let id: UUID
        let n: String
        let d: String
        let c: String
        let t: String
        let s: [Share]

        init(_ split: ExpenseSplit) {
            v = linkVersion
            id = split.id
            n = split.name
            d = split.day.text
            c = split.currencyCode
            t = Self.text(split.total, in: split)
            s = split.shares.map { Share(id: $0.id, n: $0.name, a: Self.text($0.amount, in: split)) }
        }

        func split() throws -> ExpenseSplit {
            guard let day = Day(d) else { throw LinkError.invalid }
            return try ExpenseSplit(
                id: id, name: n, day: day, currencyCode: c, total: Self.amount(t),
                shares: s.map { .init(id: $0.id, name: $0.n, amount: try Self.amount($0.a)) }
            )
        }

        private static let locale = Locale(identifier: "en_US_POSIX")

        private static func text(_ amount: Decimal, in split: ExpenseSplit) -> String {
            amount.formatted(.number.locale(locale).grouping(.never).precision(.fractionLength(split.fractionDigits)))
        }

        /// Accepts any digit count a currency can have, since that differs between OS versions and browsers.
        private static func amount(_ text: String) throws -> Decimal {
            guard text.wholeMatch(of: /[0-9]+(?:\.[0-9]{1,4})?/) != nil,
                  let amount = Decimal(string: text, locale: locale) else { throw LinkError.invalid }
            return amount
        }
    }
}
