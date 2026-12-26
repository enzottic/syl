import XCTest

@MainActor
final class ExpenseEntryTests: XCTestCase {
    private let app = XCUIApplication()

    private func startEntry(name: String) {
        app.launch()
        // The prominent iPhone tab exposes its label but not always its SwiftUI identifier.
        let add = app.buttons["Add Expense"].firstMatch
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

    private func openSpendingBreakdown(monthsAgo: Int) {
        app.launch()
        let comparison = app.buttons["dashboard-monthly-trend"].firstMatch
        XCTAssertTrue(comparison.waitForExistence(timeout: 15))
        for _ in 0..<monthsAgo { app.buttons["Previous Month"].firstMatch.tap() }
        comparison.tap()
    }

    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testAddingExpensePreservesSpendingBreakdown() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone action bar")
        openSpendingBreakdown(monthsAgo: 1)
        XCTAssertTrue(app.navigationBars["Spending Breakdown"].waitForExistence(timeout: 5))
        app.segmentedControls.buttons["By category"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Needs"].firstMatch.waitForExistence(timeout: 5))
        let bar = app.tabBars.firstMatch
        let add = app.buttons["add-expense-button"].firstMatch
        XCTAssertGreaterThan(add.frame.midX, bar.buttons["Search"].frame.maxX)
        XCTAssertGreaterThan(add.frame.midX, app.frame.width * 0.8)
        add.tap()
        let field = app.textFields["expense-name-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        dragDown(from: app.staticTexts["What did you buy?"])
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertTrue(bar.buttons["Home"].isSelected)
        XCTAssertTrue(app.segmentedControls.buttons["By category"].firstMatch.isSelected)
    }

    func testSpendingBreakdownClearsPhoneTabBarWithAllTagsShown() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone action bar")
        openSpendingBreakdown(monthsAgo: 1)

        let bar = app.tabBars.firstMatch
        let toggle = app.buttons["spending-tags-toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if toggle.frame.maxY > bar.frame.minY { app.swipeUp() }
        XCTAssertLessThanOrEqual(toggle.frame.maxY, bar.frame.minY)
        toggle.tap()
        XCTAssertTrue(app.buttons["Bills & Utilities"].firstMatch.waitForExistence(timeout: 5))
        app.scrollViews["spending-comparison"].swipeUp(velocity: .fast)
        XCTAssertLessThanOrEqual(toggle.frame.maxY, bar.frame.minY)
        XCTAssertTrue(toggle.isHittable)
    }

    func testSpendingTrendsSelectsMonthsAndWeeksInline() {
        app.launch()
        let elements = app.descendants(matching: .any)
        let card = elements["dashboard-widget-spendingTrends"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        let chart = elements["spending-trends-chart"].firstMatch
        let total = elements["spending-trends-total"].firstMatch
        let menu = card.buttons["spending-trends-timeframe"].firstMatch
        for _ in 0..<6 where !chart.isHittable { app.swipeUp() }
        XCTAssertTrue(total.isHittable)
        XCTAssertLessThan(total.frame.maxY, chart.frame.minY)
        XCTAssertFalse(card.staticTexts["Needs"].exists)
        XCTAssertEqual(menu.label, "Months")
        for timeframe in ["Months", "Weeks"] {
            if menu.label != timeframe {
                menu.tap()
                app.buttons[timeframe].firstMatch.tap()
                XCTAssertTrue(menu.wait(for: \.label, toEqual: timeframe, timeout: 5))
            }
            XCTAssertEqual(chart.buttons.count, 6)
            XCTAssertTrue(chart.buttons.element(boundBy: 5).isSelected)
            let latest = total.label
            chart.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5)).tap()
            XCTAssertTrue(chart.buttons.element(boundBy: 0).wait(for: \.isSelected, toEqual: true, timeout: 5))
            XCTAssertNotEqual(total.label, latest)
            XCTAssertTrue(card.isHittable)
        }
    }

    func testSpendingTrendsFiltersStayInTheHeader() {
        app.launch()
        let elements = app.descendants(matching: .any)
        let card = elements["dashboard-widget-spendingTrends"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        let chart = elements["spending-trends-chart"].firstMatch
        let total = elements["spending-trends-total"].firstMatch
        let filter = card.buttons["stats-filters"].firstMatch
        let clear = card.buttons["spending-trends-clear-filters"].firstMatch
        for _ in 0..<6 where !chart.isHittable { app.swipeUp() }
        let originalTotal = total.label
        let totalOffset = total.frame.minY - card.frame.minY
        let chartOffset = chart.frame.minY - card.frame.minY

        func select(_ field: String, _ option: String, expecting title: String) {
            filter.tap()
            app.buttons[field].firstMatch.tap()
            app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", option)).firstMatch.tap()
            XCTAssertTrue(clear.waitForExistence(timeout: 5))
            XCTAssertEqual(clear.value as? String, title)
            XCTAssertEqual(total.frame.minY - card.frame.minY, totalOffset, accuracy: 1)
            XCTAssertEqual(chart.frame.minY - card.frame.minY, chartOffset, accuracy: 1)
        }

        select("Tag", "Bills & Utilities", expecting: "Bills & Utilities")
        select("Category", "Needs", expecting: "Bills & Utilities · Needs")
        select("Tag", "All Tags", expecting: "Needs")
        select("Tag", "Dining", expecting: "Dining · Needs")
        clear.tap()
        XCTAssertTrue(clear.waitForNonExistence(timeout: 5))
        XCTAssertTrue(card.staticTexts["Spending Trends"].exists)
        XCTAssertEqual(total.label, originalTotal)
        XCTAssertEqual(chart.frame.minY - card.frame.minY, chartOffset, accuracy: 1)
    }

    func testSpendingBreakdownExpandsTopThreeTagsAndAlwaysShowsAllCategories() {
        // The first two seeded months have identical savings and recurring bills.
        openSpendingBreakdown(monthsAgo: 4)
        let toggle = app.buttons["spending-tags-toggle"].firstMatch
        let tagNames = ["Dining", "Groceries", "Entertainment", "Shopping", "Other", "Bills & Utilities", "Subscriptions"]
        let tags = app.buttons.matching(NSPredicate(format: "label IN %@", tagNames))
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.label, "Show all")
        XCTAssertEqual(tags.allElementsBoundByIndex.map(\.label), Array(tagNames.prefix(3)))
        if !toggle.isHittable { app.swipeUp() }
        toggle.tap()
        XCTAssertTrue(toggle.wait(for: \.label, toEqual: "Show less", timeout: 5))
        XCTAssertEqual(tags.count, tagNames.count)
        if !toggle.isHittable { app.swipeUp() }
        toggle.tap()
        XCTAssertTrue(toggle.wait(for: \.label, toEqual: "Show all", timeout: 5))
        XCTAssertEqual(tags.count, 3)

        let categories = app.segmentedControls.buttons["By category"].firstMatch
        if !categories.isHittable { app.swipeDown() }
        categories.tap()
        XCTAssertTrue(toggle.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Needs"].firstMatch.exists)
        XCTAssertTrue(app.buttons["Wants"].firstMatch.exists)
        let savings = app.buttons["Savings"].firstMatch
        XCTAssertEqual((savings.value as? String)?.filter(\.isNumber), "0")
        savings.tap()
        let amounts = app.descendants(matching: .any)["spending-change-amounts"].firstMatch
        XCTAssertTrue(amounts.waitForExistence(timeout: 5))
        XCTAssertEqual(amounts.label.filter(\.isNumber), "800800")
        savings.tap()
        XCTAssertTrue(amounts.waitForNonExistence(timeout: 5))
    }

    func testAddingFromSearchKeepsTheQuery() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPhone action bar")
        app.launch()
        XCTAssertTrue(app.buttons["add-expense-button"].firstMatch.waitForExistence(timeout: 15))
        app.selectTab("Search")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.wait(for: \.isHittable, toEqual: true, timeout: 5))
        search.tap()
        search.typeText("Coffee\n")
        let add = app.buttons["add-expense-button"].firstMatch
        XCTAssertTrue(add.wait(for: \.isHittable, toEqual: true, timeout: 5))
        add.tap()
        let entry = app.textFields["expense-name-field"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        dragDown(from: app.staticTexts["What did you buy?"])
        XCTAssertTrue(entry.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Search"].firstMatch.isSelected)
        XCTAssertEqual(search.value as? String, "Coffee")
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
        let week = app.descendants(matching: .any)["dashboard-widget-thisWeek"].firstMatch
        let newExpense = week.descendants(matching: .any)["expense-row-\(name)"].firstMatch
        XCTAssertTrue(newExpense.waitForExistence(timeout: 5))
        XCTAssertTrue(newExpense.label.contains("Wants"))
        app.selectTab("Expenses")
        let row = app.descendants(matching: .any)["expense-row-\(name)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Wants"))
        XCTAssertTrue(row.label.contains("Groceries"))
        row.tap()
        let amount = app.textFields["expense-amount-field"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("1")
        app.buttons["save-expense-changes-button"].tap()
        XCTAssertTrue(amount.waitForNonExistence(timeout: 5))
        XCTAssertTrue(row.label.dropFirst(name.count).filter(\.isNumber).hasPrefix("24501"))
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

    func testRecurringSettingsShowsTheScheduleUntilItsLastOccurrence() {
        app.launchArguments += ["-dashboardWidgetOrder", "(upcomingRecurring)"]
        let name = "Yoga \(UUID().uuidString.prefix(6))"
        startEntry(name: name)
        for digit in ["1", "8", "0", "0"] { app.buttons[digit].firstMatch.tap() }
        next()
        app.buttons["expense-category-wants"].tap()
        next()
        app.switches["expense-recurring-toggle"].switches.firstMatch.tap()
        XCTAssertTrue(app.buttons["expense-frequency-picker"].firstMatch.waitForExistence(timeout: 5))
        next()
        let save = app.buttons["save-expense-button"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["split-expense-button"].exists)
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))

        let upcoming = app.descendants(matching: .any)["dashboard-widget-upcomingRecurring"].firstMatch
        let seeAll = upcoming.buttons["see-all-recurring-expenses-button"].firstMatch
        XCTAssertTrue(seeAll.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(seeAll.label, "See All")
        seeAll.tap()
        XCTAssertTrue(app.navigationBars["Recurring Expenses"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabButton("Settings").isSelected)
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Wants"))
        XCTAssertTrue(row.label.contains("Monthly"))

        row.tap()
        let end = app.switches["End Date"].firstMatch
        XCTAssertTrue(end.waitForExistence(timeout: 5))
        if !end.isHittable { app.swipeUp() }
        end.switches.firstMatch.tap()
        let picker = app.datePickers.buttons.firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        if !picker.isHittable { app.swipeUp() }
        picker.tap()
        let previous = app.buttons["DatePicker.PreviousMonth"].firstMatch
        previous.tap()
        XCTAssertTrue(previous.wait(for: \.isEnabled, toEqual: false, timeout: 5))
        let today = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Today,'")).firstMatch
        XCTAssertTrue(today.wait(for: \.isHittable, toEqual: true, timeout: 5))
        today.tap()
        let dismiss = app.buttons["PopoverDismissRegion"].firstMatch
        if dismiss.exists {
            dismiss.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        }
        let saveSchedule = app.buttons["Save"].firstMatch
        XCTAssertTrue(saveSchedule.wait(for: \.isHittable, toEqual: true, timeout: 5))
        saveSchedule.tap()
        XCTAssertTrue(end.waitForNonExistence(timeout: 5))
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))

        app.selectTab("Expenses")
        let expense = app.descendants(matching: .any)["expense-row-\(name)"].firstMatch
        XCTAssertTrue(expense.waitForExistence(timeout: 5))
        expense.swipeLeft()
        app.buttons["delete-expense-action"].firstMatch.tap()
        app.buttons["confirm-delete-expense-and-rule-button"].firstMatch.tap()
        XCTAssertTrue(expense.waitForNonExistence(timeout: 5))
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

    private func openFirstExpense() -> XCUIElement {
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["main-tab-view"].waitForExistence(timeout: 15))
        app.selectTab("Expenses")
        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'expense-row-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.textFields["expense-name-field"].waitForExistence(timeout: 5))
        return row
    }

    func testEditExpenseShowsAmountDetailsCategoriesAndTagsInOrder() {
        _ = openFirstExpense()
        let amount = app.textFields["expense-amount-field"]
        let type = app.buttons["expense-amount-type"].firstMatch
        let name = app.textFields["expense-name-field"]
        let date = app.buttons["expense-date-button"]
        let note = app.descendants(matching: .any)["expense-note-field"].firstMatch
        let wants = app.buttons["expense-category-wants"]
        let add = app.buttons["add-expense-tag-button"]
        let tag = app.buttons["Tag: Bills & Utilities"].firstMatch
        let fields = [amount, type, name, date, note, wants, add, tag]
        for (upper, lower) in zip(fields, fields.dropFirst()) {
            XCTAssertLessThan(upper.frame.midY, lower.frame.midY)
        }
        XCTAssertEqual(wants.frame.midY, app.buttons["expense-category-needs"].frame.midY, accuracy: 1)
        XCTAssertEqual(wants.frame.midY, app.buttons["expense-category-savings"].frame.midY, accuracy: 1)
        date.tap()
        XCTAssertTrue(app.datePickers.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["save-expense-changes-button"].isHittable)
        date.tap()
        type.tap()
        app.buttons["Refund"].firstMatch.tap()
        XCTAssertEqual(type.value as? String, "Refund")
    }

    func testSplittingASavedExpenseLeavesYourShare() {
        let name = "Tacos \(UUID().uuidString.prefix(6))"
        startEntry(name: name)
        for digit in ["9", "0", "0", "0"] { app.buttons[digit].firstMatch.tap() }
        for _ in 0..<3 { next() }
        let saveNew = app.buttons["save-expense-button"]
        XCTAssertTrue(saveNew.wait(for: \.isHittable, toEqual: true, timeout: 5))
        saveNew.tap()
        XCTAssertTrue(saveNew.waitForNonExistence(timeout: 5))
        app.selectTab("Expenses")
        let row = app.descendants(matching: .any)["expense-row-\(name)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        let split = app.buttons["split-expense-button"].firstMatch
        XCTAssertTrue(split.waitForExistence(timeout: 5))
        let needs = app.buttons["expense-category-needs"]
        app.buttons["expense-category-wants"].tap()
        XCTAssertFalse(split.isEnabled)
        needs.tap()
        XCTAssertTrue(split.isEnabled)
        split.tap()

        let share = app.buttons["save-split-button"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        XCTAssertFalse(share.isEnabled)
        let person = app.textFields["split-person-field"]
        person.tap()
        person.typeText("Sam\nAlex\n")
        XCTAssertTrue(share.isEnabled)
        share.tap()

        let done = app.buttons["split-done-button"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["share-split-link-button"].firstMatch.isHittable)
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        let amount = app.textFields["expense-amount-field"]
        XCTAssertEqual((amount.value as? String)?.filter(\.isNumber), "3000")
        let note = app.descendants(matching: .any)["expense-note-field"].firstMatch
        XCTAssertTrue((note.value as? String)?.contains("Sam and Alex") == true)
        XCTAssertTrue(split.isEnabled)

        app.buttons["expense-category-wants"].tap()
        app.buttons["save-expense-changes-button"].tap()
        XCTAssertTrue(amount.waitForNonExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Wants"))
        XCTAssertTrue(row.label.dropFirst(name.count).filter(\.isNumber).hasPrefix("3000"))
        row.swipeLeft()
        app.buttons["delete-expense-action"].firstMatch.tap()
        app.alerts["Delete Expense?"].buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    }

    func testSplittingWhileAddingSavesYourShareOnce() {
        let name = "Tacos \(UUID().uuidString.prefix(6))"
        startEntry(name: name)
        for digit in ["9", "0", "0", "0"] { app.buttons[digit].firstMatch.tap() }
        for _ in 0..<3 { next() }
        let split = app.buttons["split-expense-button"].firstMatch
        let back = app.buttons["expense-back-button"]
        XCTAssertTrue(split.wait(for: \.isHittable, toEqual: true, timeout: 5))
        split.tap()

        let share = app.buttons["save-split-button"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        XCTAssertFalse(share.isEnabled)
        let person = app.textFields["split-person-field"]
        person.tap()
        for name in ["Sam", "Alex"] {
            person.typeText("\(name)\n")
            XCTAssertTrue(app.buttons["split-remove-\(name)"].waitForExistence(timeout: 5))
        }
        back.tap()
        XCTAssertTrue(split.wait(for: \.isHittable, toEqual: true, timeout: 5))
        split.tap()
        XCTAssertTrue(app.buttons["split-remove-Alex"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["split-message"].label, "This will save as $30.00, not $90.00.")
        XCTAssertTrue(share.isEnabled)
        share.doubleTap()

        let done = app.buttons["split-done-button"]
        XCTAssertTrue(done.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertFalse(back.exists)
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["discard-expense-button"].exists)

        app.selectTab("Expenses")
        let rows = app.descendants(matching: .any).matching(identifier: "expense-row-\(name)")
        let row = rows.firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(row.label.dropFirst(name.count).filter(\.isNumber).hasPrefix("3000"))
        row.swipeLeft()
        app.buttons["delete-expense-action"].firstMatch.tap()
        app.alerts["Delete Expense?"].buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    }

    func testIPadTabsStayAboveTheDashboardOnRotation() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad tab bar")
        app.launch()
        let overview = app.buttons["dashboard-monthly-overview"].firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: 15))
        let home = app.tabButton("Home")
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = orientation
            XCTAssertTrue(home.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertLessThan(home.frame.maxY, overview.frame.minY)
            XCTAssertFalse(app.buttons["Show Sidebar"].exists)
            for name in ["Expenses", "Settings", "Search"] {
                let tab = app.tabButton(name)
                XCTAssertTrue(tab.isHittable, "Missing tab \(name)")
                XCTAssertEqual(tab.frame.midY, home.frame.midY, accuracy: 1)
            }
        }
    }

    func testIPadExpenseSheetKeepsDraftOnRotationAndGuardsDismissal() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad sheet")
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        let row = openFirstExpense()
        let bar = app.navigationBars["Edit Expense"].firstMatch
        let width = bar.frame.width
        let portraitHeight = app.frame.height
        XCTAssertLessThan(width, app.frame.width)
        let wants = app.buttons["expense-category-wants"]
        let change = wants.isSelected ? app.buttons["expense-category-needs"] : wants
        change.tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.wait(for: \.frame.width, toEqual: portraitHeight, timeout: 5))
        XCTAssertEqual(bar.frame.width, width, accuracy: 1)
        XCTAssertTrue(change.isSelected)

        let backdrop = app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        let discard = app.buttons["discard-expense-changes-button"].firstMatch
        dragDown(from: bar, to: wants)
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        keepEditing()
        XCTAssertTrue(discard.waitForNonExistence(timeout: 5))
        XCTAssertTrue(change.isSelected)
        backdrop.tap()
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        keepEditing()
        XCTAssertTrue(discard.waitForNonExistence(timeout: 5))
        XCTAssertTrue(change.isSelected)
        app.buttons["cancel-edit-expense-button"].tap()
        discard.tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        XCTAssertFalse(change.isSelected)
        backdrop.tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
    }

    func testShowAllProtectsAnEditOnAnotherTab() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "The iPad editor covers the tab bar")
        let row = openFirstExpense()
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
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launchArguments += ["-dashboardWidgetOrder", "()"]
        app.launch()
        let cards = app.descendants(matching: .any)
        let overview = app.buttons["dashboard-monthly-overview"].firstMatch
        let categories = cards["dashboard-widget-categories"].firstMatch
        let week = cards["dashboard-widget-thisWeek"].firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: 15))
        XCTAssertTrue(categories.waitForExistence(timeout: 5))
        XCTAssertTrue(week.waitForExistence(timeout: 5))
        XCTAssertLessThan(overview.frame.maxY, categories.frame.minY)
        XCTAssertLessThan(categories.frame.maxX, week.frame.minX)
        XCTAssertEqual(categories.frame.width, week.frame.width, accuracy: 1)
        XCTAssertEqual(categories.frame.minY, week.frame.minY, accuracy: 1)
        if app.staticTexts["this-week-empty"].exists {
            XCTAssertEqual(categories.frame.maxY, week.frame.maxY, accuracy: 1)
        }
        let showAll = app.buttons["show-all-expenses-button"].firstMatch
        XCTAssertTrue(showAll.exists)
        app.buttons["Previous Month"].firstMatch.tap()
        XCTAssertTrue(showAll.waitForNonExistence(timeout: 5))
        XCTAssertTrue(week.waitForNonExistence(timeout: 5))

        let calendar = cards["dashboard-widget-expenseCalendar"].firstMatch
        let tags = cards["dashboard-widget-mostSpentTags"].firstMatch
        let trends = cards["dashboard-widget-spendingTrends"].firstMatch
        XCTAssertEqual(categories.frame.minY, calendar.frame.minY, accuracy: 1)
        XCTAssertLessThan(categories.frame.height, calendar.frame.height)
        XCTAssertEqual(tags.frame.minX, categories.frame.minX, accuracy: 1)
        XCTAssertEqual(tags.frame.minY - categories.frame.maxY, 12, accuracy: 1)
        XCTAssertEqual(trends.frame.minX, calendar.frame.minX, accuracy: 1)
        XCTAssertEqual(trends.frame.minY - calendar.frame.maxY, 12, accuracy: 1)

        app.buttons["Next Month"].firstMatch.tap()
        XCTAssertTrue(showAll.waitForExistence(timeout: 5))
        XCTAssertTrue(week.waitForExistence(timeout: 5))
    }

    func testWideDashboardPlacesNextCardInShorterColumn() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Wide layout")
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launchArguments += ["-dashboardWidgetOrder", "(expenseCalendar,categories,spendingTrends)"]
        app.launch()
        let cards = app.descendants(matching: .any)
        let calendar = cards["dashboard-widget-expenseCalendar"].firstMatch
        let budget = cards["dashboard-widget-categories"].firstMatch
        let trends = cards["dashboard-widget-spendingTrends"].firstMatch
        XCTAssertTrue(trends.waitForExistence(timeout: 15))
        XCTAssertLessThan(budget.frame.maxY, calendar.frame.maxY)
        XCTAssertEqual(trends.frame.minX, budget.frame.minX, accuracy: 1)
        XCTAssertEqual(trends.frame.minY - budget.frame.maxY, 12, accuracy: 1)
    }

    func testRecentExpensesFitsWholeRowsBesideCalendar() throws {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        XCUIDevice.shared.orientation = isPad ? .landscapeLeft : .portrait
        app.launchArguments += ["-dashboardWidgetOrder", "(expenseCalendar,recentExpenses)"]
        app.launch()
        let cards = app.descendants(matching: .any)
        let calendar = cards["dashboard-widget-expenseCalendar"].firstMatch
        let recent = cards["dashboard-widget-recentExpenses"].firstMatch
        XCTAssertTrue(recent.waitForExistence(timeout: 15))
        let rows = recent.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'expense-row-'")).allElementsBoundByIndex
        let last = try XCTUnwrap(rows.last)
        let bottomInset = recent.frame.maxY - last.frame.maxY
        if isPad && abs(calendar.frame.maxY - recent.frame.maxY) <= 1 {
            // An aligned pair can have up to half a row of extra space.
            XCTAssertGreaterThanOrEqual(bottomInset, 15)
            XCTAssertLessThanOrEqual(bottomInset, 16 + last.frame.height / 2 + 1)
        } else {
            XCTAssertEqual(bottomInset, 16, accuracy: 1)
        }

        if Calendar.current.component(.day, from: .now) == 1 {
            XCTAssertEqual(rows.count, 2)
        } else if isPad {
            XCTAssertEqual(calendar.frame.minY, recent.frame.minY, accuracy: 1)
            XCTAssertGreaterThanOrEqual(rows.count, 5)
            XCTAssertLessThan(calendar.frame.maxY - last.frame.maxY - 16, last.frame.height)
            if rows.count > 5 {
                XCTAssertLessThanOrEqual(recent.frame.maxY, calendar.frame.maxY + 1)
            }
        } else {
            XCTAssertGreaterThan(recent.frame.minY, calendar.frame.maxY)
            XCTAssertEqual(rows.count, 5)
        }
    }

    func testRecentExpenseSwipeActsOnTheSelectedRow() {
        app.launch()
        let recent = app.descendants(matching: .any)["dashboard-widget-recentExpenses"].firstMatch
        XCTAssertTrue(recent.waitForExistence(timeout: 15))
        let rows = recent.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'expense-row-'"))
        let row = rows.element(boundBy: 1)
        // A sliver of the row can be hittable while its center is behind the tab bar.
        let bar = app.tabBars.firstMatch
        for _ in 0..<5 {
            if row.isHittable && (!bar.exists || !bar.frame.intersects(row.frame)) { break }
            app.swipeUp()
        }
        XCTAssertTrue(row.isHittable)
        let name = String(row.identifier.dropFirst("expense-row-".count))
        let rowY = row.frame.midY
        row.swipeLeft()

        let duplicate = app.buttons["duplicate-expense-action"].firstMatch
        let delete = app.buttons["delete-expense-action"].firstMatch
        XCTAssertTrue(duplicate.waitForExistence(timeout: 5))
        XCTAssertTrue(delete.isHittable)
        XCTAssertEqual(delete.frame.midY, rowY, accuracy: 5)
        duplicate.tap()
        let field = app.textFields["expense-name-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, name)
    }

    func testHomeOverviewRemembersTheAmountAndBudgetStillOpensDetails() throws {
        app.launch()
        let overview = app.buttons["dashboard-monthly-overview"].firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: 15))
        let original = overview.label
        let originalValue = try XCTUnwrap(overview.value as? String)
        XCTAssertNil(originalValue.range(of: #"[.,]\d{2}\b"#, options: .regularExpression))
        overview.tap()
        let switched = overview.label
        XCTAssertNotEqual(original, switched)
        let switchedValue = try XCTUnwrap(overview.value as? String)
        XCTAssertNil(switchedValue.range(of: #"[.,]\d{2}\b"#, options: .regularExpression))
        app.terminate()
        app.launch()
        XCTAssertTrue(overview.waitForExistence(timeout: 15))
        XCTAssertEqual(overview.label, switched)
        overview.tap()

        let savings = app.buttons["dashboard-category-Savings"].firstMatch
        XCTAssertTrue(savings.waitForExistence(timeout: 5))
        savings.tap()
        XCTAssertTrue(app.navigationBars["Savings"].firstMatch.waitForExistence(timeout: 5))
    }

    private func openCalendarDay(_ number: Int) -> XCUIElement {
        app.launch()
        let previous = app.buttons["Previous Month"].firstMatch
        XCTAssertTrue(previous.waitForExistence(timeout: 15))
        previous.tap()
        let day = app.buttons["expense-calendar-day-\(number)"].firstMatch
        for _ in 0..<4 where !day.isHittable { app.swipeUp(velocity: .slow) }
        let date = day.label
        day.tap()
        let details = app.descendants(matching: .any)["expense-calendar-day-details"].firstMatch
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        XCTAssertTrue(details.descendants(matching: .any)[date].firstMatch.exists)
        return details
    }

    func testCalendarShowsASingleExpenseAboveItsAmountWithoutRepeatingIt() {
        let details = openCalendarDay(8)
        let name = details.staticTexts["Internet"].firstMatch
        let total = details.staticTexts["expense-calendar-day-total"].firstMatch
        XCTAssertLessThanOrEqual(name.frame.maxY, total.frame.minY)
        XCTAssertEqual(total.label.filter(\.isNumber), "5500")
        XCTAssertEqual(details.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", total.label)).count, 1)
    }

    func testCalendarItemizesMultipleExpensesBelowTheTotal() {
        let details = openCalendarDay(7)
        XCTAssertTrue(details.staticTexts["2 expenses"].exists)
        let total = details.staticTexts["expense-calendar-day-total"].firstMatch
        XCTAssertEqual(total.label.filter(\.isNumber), "10780")
        for name in ["Phone Bill", "Gas Station"] {
            let row = details.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
            XCTAssertGreaterThan(row.frame.minY, total.frame.maxY)
        }
    }

    func testCalendarOmitsTheTotalOnAnEmptyDay() {
        let details = openCalendarDay(9)
        XCTAssertTrue(details.staticTexts["No expenses"].exists)
        XCTAssertFalse(details.staticTexts["expense-calendar-day-total"].exists)
    }

    func testWeekSelectsTodayAndResetsWhenReturningFromAnotherMonth() {
        app.launch()
        let today = app.buttons["this-week-day-\(Calendar.current.component(.day, from: Date.now))"].firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 15))
        XCTAssertTrue(today.isSelected)
        let days = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'this-week-day-'"))
        XCTAssertEqual(days.count, 7)
        let alternatives = days.allElementsBoundByIndex.filter { !$0.isSelected }
        let other = alternatives.first { $0.value as? String == "No expenses" } ?? alternatives[0]
        if !other.isHittable { app.swipeUp() }
        other.tap()
        XCTAssertTrue(other.isSelected)
        XCTAssertFalse(today.isSelected)
        if other.value as? String == "No expenses" {
            let empty = app.staticTexts["this-week-empty"].firstMatch
            XCTAssertTrue(empty.waitForExistence(timeout: 5))
            XCTAssertEqual(empty.label, "No expenses")
        }
        app.buttons["Previous Month"].firstMatch.tap()
        app.buttons["Next Month"].firstMatch.tap()
        XCTAssertTrue(today.wait(for: \.isSelected, toEqual: true, timeout: 5))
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

    private func dragDown(from title: XCUIElement, to target: XCUIElement? = nil) {
        title.press(forDuration: 0.05, thenDragTo: target ?? app.buttons["expense-next-button"],
                    withVelocity: .fast, thenHoldForDuration: 0)
    }
}
