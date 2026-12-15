# Syl

Syl is a private expense tracker for iPhone and iPad. Record purchases and refunds, schedule recurring expenses, and see how much of each monthly budget is left. Apple Watch, widgets, Siri, and Shortcuts use the same ledger.

On iPhone, tap **+** at the right end of the tab bar to add an expense without losing your place. On iPad, use **+** in the Home or Expenses toolbar.

On **Home**, tap the monthly total to switch between spent and remaining. Syl remembers your choice. Tap the comparison below it to open **Spending Breakdown**. **By tag** shows the three biggest changes first. Tap **Show all** for the rest, including unchanged tags. **By category** always shows Needs, Wants, and Savings. Tap a row to compare both months' amounts or open **Spending History** for filters and weekly or monthly charts.

The comparison uses the same elapsed time last month, or both full months for past dates. Expenses with multiple tags count in each tag, but only once in the total.

Expand a **Budget** category to see its progress or open **Details**. Select a day in **This Week** to see recorded expenses and upcoming bills. **Upcoming Expenses** groups the next five recurring bills by due date and highlights today. The overview stays at the top; reorder the cards below it in **Settings > Appearance > Reorder Widgets**.

## Run locally

Open `FinanceTracker.xcodeproj` in Xcode 27 with the iOS 27 and watchOS 26.5 SDKs. Select an iOS simulator and the **FinanceTracker-Dev** scheme. Run with **Cmd-R** or run the unit test plan with **Cmd-U**.

Debug uses a separate local store and preferences, seeds an empty ledger with example data, and disables iCloud sync. To replay setup, choose **Settings > Reset Onboarding** in Debug. The **FinanceTracker** scheme launches Release, which uses the production store and private iCloud sync. Use **FinanceTracker-Screenshots** to run `OnboardingTests` or `ExpenseEntryTests` on iPhone and iPad without running the App Store screenshot captures.

## Where changes belong

- **SageKit** owns the SwiftData schema and migrations, expense writes, budget calculations, recurring schedules, and App Intents. `ExpenseStore` saves new entries and Shortcuts imports in isolated contexts so they cannot commit an unrelated edit.
- **FinanceTracker** owns SwiftUI screens and navigation. `AppConfiguration` validates local and synced preferences. `LedgerUpdates` responds to saves, bulk deletions, cloud imports, and settings changes, keeping reminders, Spotlight, widgets, and Watch snapshots current.
- **Widgets and Watch** display shared financial calculations. iOS widgets read the app group store; the Watch receives a snapshot from the phone.

Refunds are negative expenses. Recurring amounts must be positive. Changing the ledger currency does not convert saved amounts. Needs and Wants are spending limits; Savings is a goal. Recorded monthly totals include future entries, while trend charts compare spending through the current time. A recurring expense keeps its original scheduled identity even when its displayed date changes.

## Backups

**Settings > Backup** exports saved records to a location you choose. Use a Syl JSON backup to restore missing expenses, recurring rules, and their tags without overwriting existing records. CSV is for spreadsheets: importing it appends every row, even on repeat imports. Review missing tags before adding them, and confirm the currency for older CSVs that omit it.

## Shortcuts

**Get Syl Ledger Context** returns the currency, categories, budgets, tags, and recent expenses as JSON. **Add Multiple Expenses** accepts an array such as:

```json
[{"name":"Coffee","amount":4.50,"category":"Wants"}]
```

Supply a stable UUID in `id` when retrying an import. Existing IDs are skipped, and invalid rows prevent the whole batch from being saved.
