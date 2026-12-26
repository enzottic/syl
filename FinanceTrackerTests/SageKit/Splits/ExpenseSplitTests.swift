import Foundation
import Testing
@testable import SageKit

@Suite("Splitting an expense")
struct ExpenseSplitTests {
    private typealias Problem = ExpenseSplit.Problem
    private typealias Share = ExpenseSplit.Share

    private func split(
        _ total: Decimal, _ amounts: [Decimal], names: [String] = ["Sam", "Alex", "Kim"], currencyCode: String = "USD"
    ) throws -> ExpenseSplit {
        try ExpenseSplit(
            name: "Taco night", day: #require(ExpenseSplit.Day("2026-12-19")), currencyCode: currencyCode, total: total,
            shares: zip(names, amounts).map { Share(name: $0, amount: $1) }
        )
    }

    @Test(arguments: [
        ("USD", "100", 2, "33.33", "33.34"),
        ("USD", "90", 2, "30", "30"),
        ("USD", "0.05", 2, "0.01", "0.03"),
        ("JPY", "1000", 2, "333", "334"),
        ("KWD", "10", 2, "3.333", "3.334")
    ])
    func payerKeepsTheLeftover(currencyCode: String, total: String, others: Int, share: String, payer: String) throws {
        let total = try #require(Decimal(string: total))
        let each = try ExpenseSplit.equalShare(of: total, withOthers: others, currencyCode: currencyCode)
        #expect(each == Decimal(string: share))
        let split = try split(total, Array(repeating: each, count: others), currencyCode: currencyCode)
        #expect(split.payerShare == Decimal(string: payer))
    }

    @Test func equalSharesAlwaysAddUpToTheTotal() throws {
        let cent = try #require(Decimal(string: "0.01"))
        for cents in stride(from: 21, through: 20_000, by: 37) {
            let total = Decimal(cents) * cent
            for others in 1...20 {
                let each = try ExpenseSplit.equalShare(of: total, withOthers: others, currencyCode: "USD")
                let leftover = total - each * Decimal(others + 1)
                #expect(leftover >= 0 && leftover < cent * Decimal(others + 1), "\(total) with \(others)")
            }
        }
    }

    @Test func equalSplitNeedsPeopleAndEnoughMoney() throws {
        #expect(throws: Problem.nobodyAdded) {
            try ExpenseSplit.equalShare(of: 90, withOthers: 0, currencyCode: "USD")
        }
        #expect(throws: Problem.tooSmall) {
            try ExpenseSplit.equalShare(of: 2, withOthers: 2, currencyCode: "JPY")
        }
        #expect(throws: Problem.tooSmall) {
            try ExpenseSplit.equalShare(of: -90, withOthers: 2, currencyCode: "USD")
        }
    }

    @Test func customAmountsLeaveTheRestToThePayer() throws {
        #expect(try split(90, [45, 20]).payerShare == 25)
        #expect(ExpenseSplit.payerShare(of: 90, after: [Share(name: "Sam", amount: 45), Share(name: "Alex")]) == 45)
        #expect(ExpenseSplit.payerShare(of: 90, after: [Share(name: "Sam", amount: 100)]) == -10)
    }

    @Test func explainsWhatIsMissing() throws {
        #expect(throws: Problem.nobodyAdded) { try split(90, []) }
        #expect(throws: Problem.missingAmount) { try split(90, [45, 0]) }
        #expect(throws: Problem.nothingLeftForPayer(currencyCode: "USD")) { try split(90, [45, 45]) }
        #expect(throws: Problem.nothingLeftForPayer(currencyCode: "USD")) { try split(90, [100, 0]) }
        #expect(throws: Problem.missingName) { try split(90, [45], names: [" \n"]) }
        #expect(Problem.nothingLeftForPayer(currencyCode: "USD").localizedDescription
                == "Leave more than \(0.0.currencyString(code: "USD")) for your share.")
    }

    @Test func rejectsAmountsTheLedgerCannotSave() throws {
        let fraction = try #require(Decimal(string: "10.5"))
        #expect(throws: Problem.invalidAmount) { try split(-90, [45]) }
        #expect(throws: Problem.invalidAmount) { try split(0, [45]) }
        #expect(throws: Problem.invalidAmount) { try split(fraction, [5], currencyCode: "JPY") }
        #expect(throws: Problem.invalidAmount) { try split(90, [fraction], currencyCode: "JPY") }
        #expect(throws: Problem.invalidAmount) { try split(1_000_000_001, [5]) }
        #expect(throws: Problem.invalidAmount) { try split(90, [45], currencyCode: "ZZZ") }
    }

    @Test func limitsPeopleAndNames() throws {
        let twenty = Array(repeating: "Sam", count: 20)
        #expect(try split(90, twenty.map { _ in 1 }, names: twenty).payerShare == 70)
        #expect(throws: Problem.tooManyPeople) {
            try split(90, Array(repeating: 1, count: 21), names: twenty + ["Alex"])
        }
        let longest = String(repeating: "👩‍👩‍👧‍👦", count: 200)
        #expect(try split(90, [45], names: [longest]).shares[0].name == longest)
        #expect(throws: Problem.nameTooLong) { try split(90, [45], names: [longest + "a"]) }
    }

    @Test func noteNamesEveryoneAndKeepsTheOriginal() throws {
        let total = 90.0.currencyString(code: "USD")
        #expect(try split(90, [45], names: [" Sam "]).note() == "Split \(total) with Sam")

        let pair = ["Sam", "Alex"].formatted(.list(type: .and))
        let line = "Split \(total) with \(pair)"
        #expect(try split(90, [30, 30]).note(addedTo: " \n") == line)
        #expect(try split(90, [30, 30]).note(addedTo: "Paid in cash") == "Paid in cash\n\(line)")
    }

    @Test(arguments: [("USD", 33.34), ("USD", 0.07), ("USD", 19.99), ("JPY", 9000), ("KWD", 48.695)])
    func savedAmountsSurviveConversion(currencyCode: String, amount: Double) throws {
        let decimal = try #require(MonetaryAmount.decimalValue(amount, currencyCode: currencyCode))
        #expect(decimal.doubleValue == amount)
    }

    @Test func conversionDropsOnlyBinaryNoise() {
        #expect(MonetaryAmount.decimalValue(0.1 + 0.2, currencyCode: "USD") == Decimal(string: "0.3"))
        #expect(MonetaryAmount.decimalValue(12.345, currencyCode: "USD") == nil)
    }
}

@Suite("Split calendar day")
struct ExpenseSplitDayTests {
    @Test func dayStaysTheSameAcrossTimeZones() throws {
        let newYork = Calendar.gregorian(in: "America/New_York")
        for hour in [0, 12, 23] {
            let sent = try #require(newYork.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: hour)))
            let day = try #require(ExpenseSplit.Day(containing: sent, calendar: newYork))
            #expect(day.text == "2026-12-19")
            for zone in ["Asia/Tokyo", "Pacific/Kiritimati", "Pacific/Pago_Pago"] {
                let calendar = Calendar.gregorian(in: zone)
                #expect(calendar.dateComponents([.year, .month, .day], from: day.date(in: calendar))
                        == DateComponents(year: 2026, month: 12, day: 19))
            }
        }
    }

    @Test(arguments: [Calendar.Identifier.buddhist, .japanese, .islamicUmmAlQura, .hebrew])
    func deviceCalendarDoesNotChangeTheDay(identifier: Calendar.Identifier) throws {
        var device = Calendar(identifier: identifier)
        device.timeZone = try #require(TimeZone(identifier: "Asia/Bangkok"))
        let gregorian = Calendar.gregorian(in: "Asia/Bangkok")
        let noon = try #require(gregorian.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 12)))
        let day = try #require(ExpenseSplit.Day(containing: noon, calendar: device))
        #expect(day.text == "2026-12-19")
        #expect(day.date(in: device) == noon)
    }

    /// In Havana, Sunday 8 March 2026 starts at 1 AM.
    @Test func survivesADayWithoutMidnight() throws {
        let havana = Calendar.gregorian(in: "America/Havana")
        let day = try #require(ExpenseSplit.Day("2026-03-08"))
        #expect(day.date(in: havana) == havana.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12)))
        let start = havana.startOfDay(for: day.date(in: havana))
        #expect(ExpenseSplit.Day(containing: start, calendar: havana) == day)
        #expect(ExpenseSplit.Day(containing: start.addingTimeInterval(-1), calendar: havana)?.text == "2026-03-07")
    }

    @Test(arguments: [
        "2026-02-29", "2026-13-01", "2026-00-10", "2026-12-00", "0000-01-01", "2026-12-9", "26-12-19", "2026-+1-05",
        "2026-12-19T10:00:00Z", " 2026-12-19", "2026/12/19", "٢٠٢٦-١٢-١٩", ""
    ])
    func rejectsAnythingButARealDay(text: String) {
        #expect(ExpenseSplit.Day(text) == nil)
    }

    @Test func acceptsLeapDays() {
        #expect(ExpenseSplit.Day("2028-02-29") != nil)
    }
}
