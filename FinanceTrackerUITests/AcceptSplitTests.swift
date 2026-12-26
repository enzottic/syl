import XCTest

@MainActor
final class AcceptSplitTests: XCTestCase {
    private let app = XCUIApplication()
    private let expenseName = "Tacos \(UUID().uuidString.prefix(6))"

    private var summary: XCUIElement { app.descendants(matching: .any)["split-summary"].firstMatch }
    private var next: XCUIElement { app.buttons["expense-next-button"] }
    private var save: XCUIElement { app.buttons["save-expense-button"] }

    override func setUp() async throws {
        continueAfterFailure = false
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["main-tab-view"].waitForExistence(timeout: 15))
    }

    private func link(currencyCode: String = "USD", people: [String]) throws -> URL {
        let split: [String: Any] = [
            "v": 1, "id": UUID().uuidString, "n": expenseName, "c": currencyCode, "t": "90.00",
            "d": Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()),
            "s": people.map { ["id": UUID().uuidString, "n": $0, "a": "28.50"] }
        ]
        let payload = try JSONSerialization.data(withJSONObject: split).base64EncodedString()
            .replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
        return try XCTUnwrap(URL(string: "sage-dev://split#\(payload)"))
    }

    /// Leaves the running app as it is. `XCUIApplication.open` would launch it again.
    private func openWhileRunning(_ link: URL) {
        XCUIDevice.shared.system.open(link)
        let confirm = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"].firstMatch
        if confirm.waitForExistence(timeout: 3) { confirm.tap() }
    }

    private func toast(_ message: String) -> XCUIElement {
        app.descendants(matching: .any)["Success: \(message)"].firstMatch
    }

    private func share(_ name: String) -> XCUIElement {
        app.buttons.matching(identifier: "split-share-button")
            .matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    func testAcceptingAShareAddsItOnce() throws {
        let link = try link(people: ["Sam", "Alex"])
        app.open(link)
        XCTAssertTrue(share("Alex").waitForExistence(timeout: 10))
        XCTAssertFalse(next.isEnabled)
        share("Alex").tap()
        XCTAssertTrue(next.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        next.tap()

        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        for text in [expenseName, "$28.50", "Alex", "$90.00"] { XCTAssertTrue(summary.label.contains(text), text) }
        app.buttons["expense-category-savings"].tap()
        save.tap()
        XCTAssertTrue(toast("Expense saved").waitForExistence(timeout: 5))
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))

        app.open(link)
        XCTAssertTrue(share("Alex").waitForExistence(timeout: 10))
        share("Alex").tap()
        next.tap()
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(toast("Already added").waitForExistence(timeout: 5))
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))

        app.selectTab("Expenses")
        let rows = app.descendants(matching: .any).matching(identifier: "expense-row-\(expenseName)")
        // The share is saved at noon, so other expenses from today can push it off screen.
        for _ in 0..<8 where !rows.firstMatch.waitForExistence(timeout: 1) { app.swipeUp() }
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows.firstMatch.label.contains("$28.50"))
        XCTAssertTrue(rows.firstMatch.label.contains("Savings"))
    }

    func testAnotherCurrencyAsksForTheAmount() throws {
        app.open(try link(currencyCode: "EUR", people: ["Sam", "Alex"]))
        XCTAssertTrue(share("Sam").waitForExistence(timeout: 10))
        share("Sam").tap()
        next.tap()
        let amount = app.descendants(matching: .any)["expense-amount-field"].firstMatch
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        app.buttons["5"].firstMatch.tap()
        XCTAssertTrue(next.wait(for: \.isEnabled, toEqual: true, timeout: 5))

        app.buttons["expense-back-button"].tap()
        XCTAssertTrue(share("Alex").wait(for: \.isHittable, toEqual: true, timeout: 5))
        share("Alex").tap()
        next.tap()
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '€28.50'")).firstMatch.exists)
        XCTAssertFalse(next.isEnabled)
        for digit in ["3", "1", "0", "0"] { app.buttons[digit].firstMatch.tap() }
        XCTAssertTrue(next.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        next.tap()
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(summary.label.contains("$31.00"))
        XCTAssertTrue(summary.label.contains("€90.00"))
    }

    func testLinkWaitsForAnOpenDraft() throws {
        app.buttons["Add Expense"].firstMatch.tap()
        let name = app.textFields["expense-name-field"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Lunch")
        openWhileRunning(try link(people: ["Sam"]))
        XCTAssertFalse(summary.waitForExistence(timeout: 3))
        XCTAssertEqual(name.value as? String, "Lunch")

        next.tap()
        for digit in ["1", "2", "0", "0"] { app.buttons[digit].firstMatch.tap() }
        for _ in 0..<3 {
            XCTAssertTrue(next.wait(for: \.isHittable, toEqual: true, timeout: 5))
            next.tap()
        }
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(summary.label.contains(expenseName))
    }

    func testLinkWaitsForOnboarding() throws {
        let link = try link(people: ["Sam"])
        app.resetOnboarding()
        XCTAssertTrue(app.buttons["onboarding-get-started-button"].waitForExistence(timeout: 5))
        app.open(link)
        app.startOnboarding()
        openWhileRunning(link)
        XCTAssertFalse(summary.waitForExistence(timeout: 3))
        app.finishOnboarding()

        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        XCTAssertTrue(summary.label.contains(expenseName))
        app.buttons["expense-category-needs"].tap()
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
        XCTAssertFalse(toast("Already added").waitForExistence(timeout: 3), "The link opened twice")
    }
}
