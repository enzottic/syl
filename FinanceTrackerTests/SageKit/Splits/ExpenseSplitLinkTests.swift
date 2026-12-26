import Foundation
import Testing
@testable import SageKit

@Suite("Split links")
struct ExpenseSplitLinkTests {
    private typealias LinkError = ExpenseSplit.LinkError

    // The website reads these same links. Changing them breaks links people have already sent.
    // {"v":1,"id":"6F1C2B7A-3D4E-4F5A-8B9C-0D1E2F3A4B5C","n":"Taco night","d":"2026-12-19","c":"USD","t":"90.00","s":[{"id":"A1B2C3D4-0000-4000-8000-000000000001","n":"Sam","a":"30.00"},{"id":"A1B2C3D4-0000-4000-8000-000000000002","n":"Alex","a":"30.00"}]}
    private static let dollarLink = "https://getsyl.app/split#eyJ2IjoxLCJpZCI6IjZGMUMyQjdBLTNENEUtNEY1QS04QjlDLTBEMUUyRjNBNEI1QyIsIm4iOiJUYWNvIG5pZ2h0IiwiZCI6IjIwMjYtMTItMTkiLCJjIjoiVVNEIiwidCI6IjkwLjAwIiwicyI6W3siaWQiOiJBMUIyQzNENC0wMDAwLTQwMDAtODAwMC0wMDAwMDAwMDAwMDEiLCJuIjoiU2FtIiwiYSI6IjMwLjAwIn0seyJpZCI6IkExQjJDM0Q0LTAwMDAtNDAwMC04MDAwLTAwMDAwMDAwMDAwMiIsIm4iOiJBbGV4IiwiYSI6IjMwLjAwIn1dfQ"
    // {"v":1,"id":"6F1C2B7A-3D4E-4F5A-8B9C-0D1E2F3A4B5C","n":"Ramen","d":"2026-12-19","c":"JPY","t":"9000","s":[{"id":"A1B2C3D4-0000-4000-8000-000000000001","n":"Yuki","a":"3000"}]}
    private static let yenLink = "https://getsyl.app/split#eyJ2IjoxLCJpZCI6IjZGMUMyQjdBLTNENEUtNEY1QS04QjlDLTBEMUUyRjNBNEI1QyIsIm4iOiJSYW1lbiIsImQiOiIyMDI2LTEyLTE5IiwiYyI6IkpQWSIsInQiOiI5MDAwIiwicyI6W3siaWQiOiJBMUIyQzNENC0wMDAwLTQwMDAtODAwMC0wMDAwMDAwMDAwMDEiLCJuIjoiWXVraSIsImEiOiIzMDAwIn1dfQ"
    // {"v":1,"id":"6F1C2B7A-3D4E-4F5A-8B9C-0D1E2F3A4B5C","n":"Crème brûlée 🍮 & 寿司 <b>x</b>","d":"2026-12-19","c":"USD","t":"90.00","s":[{"id":"A1B2C3D4-0000-4000-8000-000000000001","n":"Zoë 👩‍👩‍👧‍👦","a":"30.00"},{"id":"A1B2C3D4-0000-4000-8000-000000000002","n":"Łukasz","a":"30.00"}]}
    private static let emojiLink = "https://getsyl.app/split#eyJ2IjoxLCJpZCI6IjZGMUMyQjdBLTNENEUtNEY1QS04QjlDLTBEMUUyRjNBNEI1QyIsIm4iOiJDcsOobWUgYnLDu2zDqWUg8J-NriAmIOWvv-WPuCA8Yj54PC9iPiIsImQiOiIyMDI2LTEyLTE5IiwiYyI6IlVTRCIsInQiOiI5MC4wMCIsInMiOlt7ImlkIjoiQTFCMkMzRDQtMDAwMC00MDAwLTgwMDAtMDAwMDAwMDAwMDAxIiwibiI6Ilpvw6sg8J-RqeKAjfCfkanigI3wn5Gn4oCN8J-RpiIsImEiOiIzMC4wMCJ9LHsiaWQiOiJBMUIyQzNENC0wMDAwLTQwMDAtODAwMC0wMDAwMDAwMDAwMDIiLCJuIjoixYF1a2FzeiIsImEiOiIzMC4wMCJ9XX0"

    private static let share = #"{"id":"A1B2C3D4-0000-4000-8000-000000000001","n":"Sam","a":"30.00"}"#

    private func url(_ json: String) -> URL {
        let payload = Data(json.utf8).base64EncodedString()
            .replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
        return URL(string: "https://getsyl.app/split#\(payload)")!
    }

    private func json(
        v: String = "1", id: String = "6F1C2B7A-3D4E-4F5A-8B9C-0D1E2F3A4B5C", n: String = "Taco night",
        d: String = "2026-12-19", c: String = "USD", t: String = "90.00", s: String = "[\(share)]"
    ) -> String {
        #"{"v":\#(v),"id":"\#(id)","n":"\#(n)","d":"\#(d)","c":"\#(c)","t":"\#(t)","s":\#(s)}"#
    }

    private func split(
        _ name: String, currencyCode: String = "USD", total: Decimal = 90, _ shares: KeyValuePairs<String, Decimal>
    ) throws -> ExpenseSplit {
        try ExpenseSplit(
            id: #require(UUID(uuidString: "6F1C2B7A-3D4E-4F5A-8B9C-0D1E2F3A4B5C")), name: name,
            day: #require(ExpenseSplit.Day("2026-12-19")), currencyCode: currencyCode, total: total,
            shares: shares.enumerated().map { index, share in
                try .init(id: #require(UUID(uuidString: "A1B2C3D4-0000-4000-8000-00000000000\(index + 1)")),
                          name: share.key, amount: share.value)
            }
        )
    }

    private func references() throws -> [(link: String, split: ExpenseSplit)] {
        try [
            (Self.dollarLink, split("Taco night", ["Sam": 30, "Alex": 30])),
            (Self.yenLink, split("Ramen", currencyCode: "JPY", total: 9000, ["Yuki": 3000])),
            (Self.emojiLink, split("Crème brûlée 🍮 & 寿司 <b>x</b>", ["Zoë 👩‍👩‍👧‍👦": 30, "Łukasz": 30]))
        ]
    }

    @Test func opensTheReferenceLinks() throws {
        let opened = try references().map { try ExpenseSplit(link: #require(URL(string: $0.link))) }
        #expect(try opened == references().map(\.split))
        #expect(opened.map(\.payerShare) == [30, 6000, 30])
    }

    @Test func createdLinksHoldTheSameFieldsAsTheReferenceLinks() throws {
        func fields(_ link: String) throws -> NSDictionary {
            let payload = try String(#require(link.split(separator: "#").last))
                .replacing(".", with: "").replacing("-", with: "+").replacing("_", with: "/")
            let padded = payload + String(repeating: "=", count: (4 - payload.count % 4) % 4)
            let data = try #require(Data(base64Encoded: padded))
            return try #require(JSONSerialization.jsonObject(with: data) as? NSDictionary)
        }
        for (reference, split) in try references() {
            let link = try split.link().absoluteString
            #expect(link.wholeMatch(of: /https:\/\/getsyl\.app\/split#[A-Za-z0-9_.-]+/) != nil)
            #expect(try fields(link) == fields(reference))
        }
    }

    @Test(arguments: [("USD", "1234567.89", "0.01"), ("JPY", "1000000000", "1"), ("KWD", "10.500", "3.005")])
    func createdLinksOpenAgain(currencyCode: String, total: String, amount: String) throws {
        let split = try ExpenseSplit(
            name: #"Café "50/50" 🌮 \ ???>>>"#, day: #require(ExpenseSplit.Day("2028-02-29")), currencyCode: currencyCode,
            total: #require(Decimal(string: total)), shares: [.init(name: "Zoë", amount: #require(Decimal(string: amount)))]
        )
        #expect(try ExpenseSplit(link: split.link()) == split)
    }

    /// Messages finds links with the same detector.
    @Test(arguments: [1, 2, 3, ExpenseSplit.maximumShares])
    func messagesKeepsTheWholeLink(people: Int) throws {
        let split = try ExpenseSplit(
            name: "Dinner", day: #require(ExpenseSplit.Day("2026-12-26")), currencyCode: "USD", total: 850,
            shares: (1...people).map { .init(name: "Person \($0)", amount: 28.5) }
        )
        let link = try split.link()
        let text = "Dinner: \(link.absoluteString) thanks"
        let detector = try NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let found = detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).map(\.url)
        #expect(found == [link])
        #expect(try ExpenseSplit(link: link) == split)
    }

    @Test(arguments: [
        ("https://getsyl.app/split#abc", true), ("https://getsyl.app/split/?ref=1#abc", true),
        ("HTTPS://GetSyl.app/split", true), ("sage://split#abc", true), ("sage-dev://split#abc", true),
        ("http://getsyl.app/split#abc", false), ("https://getsyl.app/privacy#abc", false),
        ("https://getsyl.app/split/more#abc", false), ("https://getsyl.app.example.com/split#abc", false),
        ("https://example.com/split#abc", false), ("sage://add-expense", false), ("file:///split#abc", false)
    ])
    func recognizesSplitLinks(link: String, expected: Bool) throws {
        #expect(try ExpenseSplit.isLink(#require(URL(string: link))) == expected)
    }

    @Test(arguments: ["sage", "sage-dev"])
    func opensAppSchemes(scheme: String) throws {
        let link = Self.dollarLink.replacing("https://getsyl.app/split", with: "\(scheme)://split")
        #expect(try ExpenseSplit(link: #require(URL(string: link))) == references()[0].split)
    }

    @Test func newerVersionsAskForAnUpdate() {
        #expect(throws: LinkError.needsNewerVersion) { try ExpenseSplit(link: url(json(v: "2"))) }
        #expect(throws: LinkError.needsNewerVersion) { try ExpenseSplit(link: url(#"{"v":2,"people":[]}"#)) }
        #expect(throws: LinkError.needsNewerVersion) { try ExpenseSplit(link: url(json(v: "0"))) }
        for version in [#""2""#, "null", "true", "1.5"] {
            #expect(throws: LinkError.invalid, "\(version)") { try ExpenseSplit(link: url(json(v: version))) }
        }
    }

    @Test func ignoresUnknownFields() throws {
        let json = json().replacing(#"{"v":1"#, with: #"{"future":{"x":[1]},"v":1"#)
        #expect(try ExpenseSplit(link: url(json)).name == "Taco night")
    }

    @Test func rejectsInvalidDetails() {
        let second = Self.share.replacing("A1B2C3D4", with: "B1B2C3D4")
        let people = (10...30).map { Self.share.replacing("A1B2C3D4", with: "A1B2C3\($0)").replacing("30.00", with: "1.00") }
        let invalid = [
            json(id: "not-a-uuid"), json(n: "  "), json(n: String(repeating: "a", count: 201)),
            json(d: "2026-02-30"), json(d: "2026-12-19T00:00:00Z"), json(c: "ZZZ"), json(c: "usd"), json(c: ""),
            json(s: "[]"), json(s: "null"), json(s: "[\(Self.share),\(Self.share.replacing("A1B2C3D4", with: "a1b2c3d4"))]"),
            json(s: "[\(people.joined(separator: ","))]"),
            json(t: "30.00"), json(t: "20.00"), json(t: "60.00", s: "[\(Self.share),\(second)]"),
            json(s: "[\(Self.share.replacing("30.00", with: "0.00"))]"),
            json(s: "[\(Self.share.replacing("30.00", with: "-5.00"))]"),
            json(s: "[\(Self.share.replacing("Sam", with: " "))]")
        ]
        for json in invalid {
            #expect(throws: LinkError.invalid, "\(json)") { try ExpenseSplit(link: url(json)) }
        }
    }

    @Test(arguments: [
        "90.00000", "+90.00", "-90.00", "9e1", "9,000.00", "90,00", " 90.00", "90.00 ", ".90", "90.",
        "0x5A.00", "NaN", "inf", "٩٠.٠٠", "0.0000", ""
    ])
    func rejectsMalformedAmounts(total: String) {
        #expect(throws: LinkError.invalid) { try ExpenseSplit(link: url(json(t: total))) }
    }

    @Test(arguments: ["9000", "9000.0", "9000.00", "9000.000", "9000.0000"], ["USD", "JPY", "HUF", "KWD"])
    func digitCountDoesNotMatter(total: String, currencyCode: String) throws {
        let split = try ExpenseSplit(link: url(json(c: currencyCode, t: total)))
        #expect(split.total == 9000)
        #expect(split.payerShare == 8970)
        #expect(split.ledgerAmount(of: split.shares[0], ledgerCurrencyCode: currencyCode) == 30)
    }

    @Test func keepsDigitsTheLedgerCannotRecord() throws {
        let share = Self.share.replacing("30.00", with: "30.5")
        let split = try ExpenseSplit(link: url(json(c: "JPY", t: "90.0001", s: "[\(share)]")))
        #expect(split.payerShare == Decimal(string: "59.5001"))
        #expect(split.ledgerAmount(of: split.shares[0], ledgerCurrencyCode: "JPY") == nil)
        #expect(split.currencyString(split.shares[0].amount).contains("30.5"))
        #expect(try ExpenseSplit(link: split.link()) == split)
    }

    @Test func ledgerAmountNeedsTheSameCurrency() throws {
        let split = try split("Taco night", total: 100, ["Sam": #require(Decimal(string: "33.34"))])
        #expect(split.ledgerAmount(of: split.shares[0], ledgerCurrencyCode: "USD") == 33.34)
        #expect(split.ledgerAmount(of: split.shares[0], ledgerCurrencyCode: "EUR") == nil)
    }

    /// The website shows this link, but the ledger could never save it.
    @Test func rejectsAmountsAboveTheLedgerLimit() throws {
        // "t":"90071992547409931.01"
        let huge = "https://getsyl.app/split#eyJ2IjoxLCJpZCI6IjZGMUMyQjdBLTNENEUtNEY1QS04QjlDLTBEMUUyRjNBNEI1QyIsIm4iOiJUYWNvIG5pZ2h0IiwiZCI6IjIwMjYtMTItMTkiLCJjIjoiVVNEIiwidCI6IjkwMDcxOTkyNTQ3NDA5OTMxLjAxIiwicyI6W3siaWQiOiJBMUIyQzNENC0wMDAwLTQwMDAtODAwMC0wMDAwMDAwMDAwMDEiLCJuIjoiU2FtIiwiYSI6IjAuMDIifV19"
        #expect(throws: LinkError.invalid) { try ExpenseSplit(link: #require(URL(string: huge))) }
        #expect(throws: LinkError.invalid) { try ExpenseSplit(link: url(json(t: "1000000000.0001"))) }
        #expect(try ExpenseSplit(link: url(json(t: "1000000000.00"))).payerShare == 999_999_970)
    }

    @Test func rejectsHostilePayloads() throws {
        let payload = try #require(Self.dollarLink.split(separator: "#").last)
        let links = [
            "https://getsyl.app/split", "https://getsyl.app/split#", "https://getsyl.app/split#%00%FF",
            "https://getsyl.app/split#\(payload)=", "https://getsyl.app/split#\(payload)A", "https://getsyl.app/split#A",
            "https://getsyl.app/split#\(payload.dropLast(40))", "https://getsyl.app/split#_____w",
            "https://example.com/split#\(payload)"
        ]
        for link in links {
            #expect(throws: LinkError.invalid, "\(link)") { try ExpenseSplit(link: #require(URL(string: link))) }
        }
        let payloads = [
            "[]", "null", "1", "{", #"{"v":1}"#, #"{"v":1e999}"#, String(repeating: "[", count: 5_000),
            json(t: String(repeating: "9", count: 3_000) + ".00"), json(n: #"\ud800"#)
        ]
        for json in payloads {
            #expect(throws: LinkError.invalid, "\(json.prefix(80))") { try ExpenseSplit(link: url(json)) }
        }
    }

    @Test func linksStayWithinTheLengthLimit() throws {
        func split(people: Int) throws -> ExpenseSplit {
            try ExpenseSplit(
                name: "Trip", day: #require(ExpenseSplit.Day("2026-12-19")), currencyCode: "USD", total: 90,
                shares: (0..<people).map { _ in .init(name: String(repeating: "é", count: 200), amount: 1) }
            )
        }
        #expect(try split(people: 10).link().absoluteString.count <= 8_000)
        #expect(throws: LinkError.tooLong) { try split(people: 20).link() }

        let padding = #","x":""# + String(repeating: "a", count: 6_000) + #""}"#
        #expect(throws: LinkError.invalid) { try ExpenseSplit(link: url(json().dropLast() + padding)) }
    }
}
