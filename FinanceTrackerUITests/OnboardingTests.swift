import XCTest

@MainActor
final class OnboardingTests: XCTestCase {
    private let app = XCUIApplication()
    private var progress: XCUIElement { app.descendants(matching: .any)["onboarding-progress"].firstMatch }

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = UIDevice.current.userInterfaceIdiom == .pad ? .landscapeLeft : .portrait
    }

    func testIncomeKeypadRequiresPositiveWholeUnitsAndLimitsDigits() {
        app.launchOnboarding()
        let next = app.buttons["onboarding-budget-continue-button"]
        let amount = app.staticTexts["onboarding-income-field"]
        XCTAssertLessThanOrEqual(app.buttons["0"].firstMatch.frame.maxY, progress.frame.minY)
        XCTAssertFalse(next.isEnabled)
        app.enterIncome("0")
        XCTAssertFalse(next.isEnabled)
        XCTAssertTrue(app.staticTexts["Enter an amount above zero."].exists)
        app.segmentedControls["onboarding-income-frequency-picker"].buttons["Weekly"].tap()
        app.enterIncome("123456789")
        XCTAssertEqual((amount.value as? String)?.filter(\.isNumber), "12345678")
        XCTAssertTrue(app.staticTexts["onboarding-monthly-equivalent"].exists)
        app.buttons["Delete last digit"].tap()
        XCTAssertEqual((amount.value as? String)?.filter(\.isNumber), "1234567")
        app.buttons["Clear amount"].tap()
        XCTAssertFalse(next.isEnabled)
        XCTAssertFalse(app.staticTexts["onboarding-monthly-equivalent"].exists)
    }

    func testMonthlyEquivalentCarriesThroughSplitAndReview() throws {
        app.launchOnboarding()
        app.enterIncome("1200")
        let elements = app.descendants(matching: .any)
        let amount = app.staticTexts["onboarding-income-field"]
        let amountY = amount.frame.midY
        XCTAssertEqual((amount.value as? String)?.filter(\.isNumber), "1200")
        let equivalent = app.staticTexts["onboarding-monthly-equivalent"]
        XCTAssertFalse(equivalent.exists)
        let frequency = app.segmentedControls["onboarding-income-frequency-picker"]
        frequency.buttons["Biweekly"].tap()
        XCTAssertTrue(equivalent.waitForExistence(timeout: 5))
        XCTAssertEqual(equivalent.label.filter(\.isNumber), "2600")
        XCTAssertGreaterThan(equivalent.frame.midY, amountY)
        XCTAssertLessThan(equivalent.frame.midY, elements["onboarding-currency-picker"].firstMatch.frame.midY)
        frequency.buttons["Weekly"].tap()
        let monthly = equivalent.label.filter(\.isNumber)
        XCTAssertEqual(monthly, "5200")
        XCTAssertEqual(amount.frame.midY, amountY, accuracy: 1)
        app.buttons["onboarding-budget-continue-button"].tap()

        let total = app.staticTexts["onboarding-plan-total"]
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertEqual((total.value as? String)?.filter(\.isNumber), monthly)
        XCTAssertEqual(total.frame.midY, amountY, accuracy: 1)
        XCTAssertLessThanOrEqual(elements["Savings"].firstMatch.frame.maxY, progress.frame.minY)

        let bar = elements["onboarding-allocation-bar"].firstMatch
        let first = elements["onboarding-needs-divider"].firstMatch
        let second = elements["onboarding-savings-divider"].firstMatch
        first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: bar.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        XCTAssertEqual(first.value as? String, "Needs 80%, Wants 0%")
        second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: bar.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.75)))
        XCTAssertEqual(second.value as? String, "Wants 10%, Savings 10%")
        let adjustedWants = try XCTUnwrap(elements["Wants"].firstMatch.value as? String)

        app.buttons["onboarding-back-button"].tap()
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertEqual((amount.value as? String)?.filter(\.isNumber), "1200")
        app.buttons["onboarding-budget-continue-button"].tap()
        app.buttons["onboarding-allocation-continue-button"].tap()
        XCTAssertTrue(elements["onboarding-sync-description"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["onboarding-back-button"].tap()
        XCTAssertEqual(elements["Wants"].firstMatch.value as? String, adjustedWants)
        app.buttons["onboarding-allocation-continue-button"].tap()
        app.buttons["onboarding-sync-continue-button"].tap()
        let subtitle = app.staticTexts["You can add more later"]
        XCTAssertTrue(subtitle.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(subtitle.frame.midY, app.staticTexts["onboarding-step-title"].frame.midY)
        let tag = app.buttons["onboarding-tag-Shopping"]
        XCTAssertTrue(tag.isSelected)
        tag.tap()
        XCTAssertFalse(tag.isSelected)
        app.buttons["onboarding-tags-continue-button"].tap()
        app.buttons["onboarding-reminders-continue-button"].tap()
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        let readyTitle = app.staticTexts["onboarding-step-title"]
        let needs = elements["Needs"].firstMatch
        XCTAssertEqual(readyTitle.label, "your budget is ready!")
        XCTAssertEqual((total.value as? String)?.filter(\.isNumber), monthly)
        XCTAssertGreaterThan(total.frame.minY, readyTitle.frame.maxY)
        XCTAssertLessThan(total.frame.maxY, needs.frame.minY)
        XCTAssertLessThan(total.frame.midX, readyTitle.frame.midX)
        XCTAssertEqual(elements["Wants"].firstMatch.value as? String, adjustedWants)
    }

    func testLargerTextKeepsIncomeAndAllocationReachable() {
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launchOnboarding()
        app.buttons["onboarding-income-frequency-picker"].tap()
        app.buttons["Weekly"].tap()
        app.enterIncome("1200")
        app.scrollViews.firstMatch.swipeUp()
        let amount = app.staticTexts["onboarding-income-field"]
        let equivalent = app.staticTexts["onboarding-monthly-equivalent"]
        XCTAssertTrue(amount.isHittable)
        XCTAssertGreaterThan(amount.frame.midY, app.frame.minY)
        XCTAssertTrue(equivalent.isHittable)
        XCTAssertGreaterThan(equivalent.frame.midY, amount.frame.midY)
        XCTAssertLessThanOrEqual(app.buttons["Clear amount"].frame.maxY, progress.frame.minY)
        let next = app.buttons["onboarding-budget-continue-button"]
        XCTAssertTrue(next.isHittable)
        next.tap()
        let total = app.staticTexts["onboarding-plan-total"]
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertEqual((total.value as? String)?.filter(\.isNumber), "5200")
        let savings = app.descendants(matching: .any)["Savings"].firstMatch
        for _ in 0..<3 where savings.frame.maxY > progress.frame.minY {
            app.scrollViews.firstMatch.swipeUp()
        }
        XCTAssertLessThanOrEqual(savings.frame.maxY, progress.frame.minY)
        XCTAssertTrue(app.buttons["onboarding-allocation-continue-button"].isHittable)
    }

    func testFinishHandsOffToInteractiveDashboard() {
        // A launch argument overriding hasOpenedAppOnce would also mask the write on Finish.
        app.launch()
        if app.descendants(matching: .any)["main-tab-view"].firstMatch.waitForExistence(timeout: 5) {
            app.resetOnboarding()
        }
        app.startOnboarding()
        app.finishOnboarding()
        let finish = app.buttons["onboarding-start-tracking-button"]

        let add = app.buttons["add-expense-button"].firstMatch
        XCTAssertTrue(add.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertFalse(finish.exists)
        XCTAssertFalse(progress.exists)
        add.tap()
        XCTAssertTrue(app.textFields["expense-name-field"].waitForExistence(timeout: 5))
    }
}

extension XCUIApplication {
    func launchOnboarding() {
        // Override the Debug seeder for this launch without resetting the saved setup.
        launchArguments += ["-hasOpenedAppOnce", "NO"]
        launch()
        startOnboarding()
    }

    func resetOnboarding() {
        selectTab("Settings")
        let reset = buttons["Reset Onboarding"].firstMatch
        for _ in 0..<3 where !reset.isHittable { swipeUp(velocity: .fast) }
        reset.tap()
    }

    func startOnboarding() {
        let start = buttons["onboarding-get-started-button"]
        XCTAssertTrue(start.wait(for: \.isHittable, toEqual: true, timeout: 15))
        start.tap()
        XCTAssertTrue(staticTexts["onboarding-income-field"].waitForExistence(timeout: 5))
    }

    func finishOnboarding() {
        enterIncome("5000")
        for step in ["budget", "allocation", "sync", "tags", "reminders"] {
            buttons["onboarding-\(step)-continue-button"].tap()
        }
        buttons["onboarding-start-tracking-button"].tap()
    }

    func enterIncome(_ digits: String) {
        for digit in digits {
            buttons[String(digit)].firstMatch.tap()
        }
    }
}
