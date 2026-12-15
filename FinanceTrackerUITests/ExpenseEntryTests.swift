import XCTest

@MainActor
final class ExpenseEntryTests: XCTestCase {
    private let app = XCUIApplication()

    private func startEntry(name: String) {
        continueAfterFailure = false
        app.launch()
        let add = app.buttons["add-expense-button"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 15))
        add.tap()
        let field = app.textFields["expense-name-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(name)
        next()
    }

    private func next() {
        let button = app.buttons["expense-next-button"]
        XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 5))
        button.tap()
    }

    func testSaveAfterBackNavigationWithKeyboardOpen() {
        let name = "Market \(UUID().uuidString.prefix(6))"
        startEntry(name: name)
        for digit in ["2", "4", "5", "0"] { app.buttons[digit].firstMatch.tap() }
        next()
        app.buttons["expense-category-wants"].tap()
        next()
        XCTAssertTrue(app.switches["expense-recurring-toggle"].waitForExistence(timeout: 5))
        app.buttons["expense-back-button"].tap()
        XCTAssertTrue(app.buttons["expense-category-wants"].isSelected)
        next()
        next()

        let groceries = app.buttons["Tag: Groceries"].firstMatch
        XCTAssertTrue(groceries.waitForExistence(timeout: 5))
        groceries.tap()
        XCTAssertTrue(groceries.isSelected)
        let note = app.descendants(matching: .any)["expense-note-field"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.tap()
        note.typeText("Produce")
        let save = app.buttons["save-expense-button"]
        XCTAssertTrue(save.isHittable)
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
        app.selectTab("Expenses")
        let row = app.descendants(matching: .any)["expense-row-\(name)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Wants"))
        XCTAssertTrue(row.label.contains("Groceries"))
        row.swipeLeft()
        app.buttons["delete-expense-action"].firstMatch.tap()
        app.alerts["Delete Expense?"].buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    }

    func testLargeTextKeepsFocusedNoteAboveSave() {
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        startEntry(name: "Lunch")
        app.buttons["2"].firstMatch.tap()
        next()
        next()
        next()

        let note = app.descendants(matching: .any)["expense-note-field"].firstMatch
        let save = app.buttons["save-expense-button"]
        XCTAssertTrue(save.wait(for: \.isHittable, toEqual: true, timeout: 5))
        if !note.isHittable { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(note.isHittable)
        note.tap()
        note.typeText("Draft")
        XCTAssertLessThanOrEqual(note.frame.maxY, save.frame.minY)
        XCTAssertTrue(save.isHittable)
    }

    func testSwipeToDismissKeepsDraftUntilDiscarded() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPad uses a floating form")
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        startEntry(name: "Groceries")
        dragDown(from: app.staticTexts["Amount"].firstMatch)
        let discard = app.buttons["discard-expense-button"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        keepEditing()
        XCTAssertTrue(discard.waitForNonExistence(timeout: 5))
        app.buttons["expense-back-button"].tap()
        XCTAssertEqual(app.textFields["expense-name-field"].value as? String, "Groceries")
        dragDown(from: app.staticTexts["What did you buy?"])
        discard.tap()
        XCTAssertTrue(app.textFields["expense-name-field"].waitForNonExistence(timeout: 5))
    }

    func testShowAllProtectsAnEditOnAnotherTab() {
        continueAfterFailure = false
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["main-tab-view"].waitForExistence(timeout: 15))
        app.selectTab("Expenses")
        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'expense-row-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        let note = app.descendants(matching: .any)["expense-note-field"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.tap()
        note.typeText("Draft")
        let done = app.buttons["expense-keyboard-continue-button"].firstMatch
        if done.isHittable { done.tap() }
        app.selectTab("Home")

        let showAll = app.buttons["show-all-expenses-button"].firstMatch
        for _ in 0..<4 where !showAll.isHittable { app.swipeUp() }
        XCTAssertTrue(showAll.isHittable)
        showAll.tap()
        let discard = app.buttons["discard-expense-changes-button"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        keepEditing()
        XCTAssertTrue(discard.waitForNonExistence(timeout: 5))
        XCTAssertTrue((note.value as? String)?.contains("Draft") == true)
        app.buttons["back-expense-button"].tap()
        discard.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }

    func testDashboardPairsCardsAndHidesCurrentOnlyContentInPastMonths() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Wide layout")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
        let cards = app.descendants(matching: .any)
        let overview = cards["dashboard-widget-monthlyOverview"].firstMatch
        let categories = cards["dashboard-widget-categories"].firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: 15))
        XCTAssertTrue(categories.waitForExistence(timeout: 5))
        XCTAssertLessThan(overview.frame.maxX, categories.frame.minX)
        XCTAssertEqual(overview.frame.height, categories.frame.height, accuracy: 1)
        let showAll = app.buttons["show-all-expenses-button"].firstMatch
        XCTAssertTrue(showAll.exists)
        app.buttons["Previous Month"].firstMatch.tap()
        XCTAssertTrue(showAll.waitForNonExistence(timeout: 5))
        app.buttons["Next Month"].firstMatch.tap()
        XCTAssertTrue(showAll.waitForExistence(timeout: 5))
    }

    private func keepEditing() {
        let popover = app.popovers.firstMatch
        guard popover.exists else {
            app.buttons["Keep Editing"].firstMatch.tap()
            return
        }
        // The dismiss region's center can land on Discard at larger text sizes.
        let y: CGFloat = popover.frame.midY <= app.frame.midY ? 0.9 : 0.1
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y)).tap()
    }

    private func dragDown(from title: XCUIElement) {
        title.press(forDuration: 0.05, thenDragTo: app.buttons["expense-next-button"],
                    withVelocity: .fast, thenHoldForDuration: 0)
    }
}
