# Syl

Syl is a private expense tracker for iPhone and iPad. Record purchases and refunds, schedule recurring expenses, and see how much of each monthly budget is left. Apple Watch, widgets, Siri, and Shortcuts use the same ledger.

On iPhone, tap **+** at the right end of the tab bar to add an expense without losing your place. On iPad, switch views with the tabs at the top and tap **+** in the Home or Expenses toolbar.

Tap an expense to edit it. On iPad, the editor opens in a sheet over the current list. Tap the amount to change it, or use the menu below it to switch between **Expense** and **Refund**. Tap **Save** to keep your changes.

To share the cost, tap **Split with others** in the editor and send everyone the same link. Your expense drops to your share, and each person can open the link in Syl to add theirs.

**Settings > Recurring Expenses** lists active schedules in order of their next expense. Tap a row to edit the schedule. When a schedule ends, it leaves this list without removing past expenses.

On **Home**, tap the monthly total to switch between spent and remaining. Syl remembers your choice. Tap the comparison below it to open **Spending Breakdown**. **By tag** shows the three biggest changes first. Tap **Show all** for the rest, including unchanged tags. **By category** always shows Needs, Wants, and Savings. Tap a row to compare both months' amounts.

The comparison uses the same elapsed time last month, or both full months for past dates. Expenses with multiple tags count in each tag, but only once in the total.

**Spending Trends** is the last card on **Home** by default. Use the menu in the card header to compare six months or weeks ending today or at the end of the selected month. Stripes mark the period still in progress. Tap a bar to see its total above the chart without changing the rest of Home. Active tag and category filters replace the card title. Tap **×** to clear both, or use the filter menu to change just one.

On wide screens, cards fill the shorter of two columns that scroll together. Cards of similar height line up. **Recent Expenses** shows the latest five entries and adds more when whole rows fit beside the neighboring card. Tap **Show All** for the full list. The overview stays at the top; reorder the cards below it in **Settings > Appearance > Reorder Widgets**.

**Budget** shows the share of your monthly income used. Expand a category to see its progress or open **Details**. **Upcoming Expenses** lists the next five recurring bills in due-date order and highlights bills due today. Tap **See All** to manage all active schedules in **Settings > Recurring Expenses**. Select a day in **This Week** to see recorded expenses and upcoming bills. A solid dot marks recorded expenses and a hollow dot marks days with only upcoming bills.

In **Expense Calendar**, a solid outline marks today and a dashed outline marks days with upcoming bills. Tap a date to see the expense name and amount in a popover. For days with multiple expenses, the popover shows the day's total above an itemized list. Upcoming bills are included in the total and labeled separately from recorded expenses.

## Run locally

Open `FinanceTracker.xcodeproj` in Xcode 27 with the iOS 27 and watchOS 26.5 SDKs. Select an iOS simulator and the **FinanceTracker-Dev** scheme. Run with **Cmd-R** or run the unit test plan with **Cmd-U**.

Debug uses a separate local store and preferences, seeds an empty ledger with example data, and disables iCloud sync. To replay setup, choose **Settings > Reset Onboarding** in Debug. The **FinanceTracker** scheme launches Release, which uses the production store and private iCloud sync. Use **FinanceTracker-Screenshots** to run `OnboardingTests` or `ExpenseEntryTests` on iPhone and iPad without running the App Store screenshot captures.

## Mac app

**SylMac** is a native SwiftUI app that shares the FinanceTracker screens and SageKit. It replaces the iPhone's tab bar, expense form and settings list with a sidebar, a Mac form and a Settings window. `SylMac/Compatibility` stands in for the iOS-only modifiers that shared screens use.

**SylMac-Dev** launches Debug with example data and iCloud off. **SylMac** launches Release. `SYL_CLOUDKIT_ENVIRONMENT` in the target's Release settings selects the iCloud database from the build action, and each one has its own local store:

- `Development`, used when you run or build, matches a **FinanceTracker** build installed on a phone from Xcode.
- `Production`, used when you archive, matches TestFlight and the App Store.

To share the Mac app outside the App Store, archive **SylMac**, then choose **Distribute App > Direct Distribution** in the Organizer to sign it with a Developer ID and notarize it. Deploy any new CloudKit schema to Production first.

### Agents

While the Mac app is open, agents such as Claude Code can read and update the ledger over MCP. The **Agents** tab in Settings turns access on, makes it read-only, and shows recent requests. Access is off until you turn it on. Agents start `syl-mcp`, which finds the running app through `~/.syl-bridge/connection.json` and opens Syl when it isn't running.

Xcode builds `syl-mcp` from `Tools/SylMCPProxy` and embeds it in `Syl.app/Contents/Helpers`, so the app is the only download. Settings shows the command that connects an agent to that copy. Check the connection by running the helper with `--check`, plus `--dev` for a Debug build.

## Where changes belong

- **SageKit** owns the SwiftData schema and migrations, expense writes, budget calculations, recurring schedules, and App Intents. `ExpenseStore` saves new entries and Shortcuts imports in isolated contexts so they cannot commit an unrelated edit.
- **FinanceTracker** owns SwiftUI screens and navigation. `AppConfiguration` validates local and synced preferences. `LedgerUpdates` responds to saves, bulk deletions, cloud imports, and settings changes, keeping reminders, Spotlight, widgets, and Watch snapshots current.
- **Widgets and Watch** display shared financial calculations. iOS widgets read the app group store; the Watch receives a snapshot from the phone.

Refunds are negative expenses. Recurring amounts must be positive. Changing the ledger currency does not convert saved amounts. Needs and Wants are spending limits; Savings is a goal. Recorded monthly totals include future entries, while trend charts compare spending through the current time. A recurring expense keeps its original scheduled identity even when its displayed date changes.

## Backups

**Settings > Backup** exports saved records to a location you choose. Use a Syl JSON backup to restore missing expenses, recurring rules, and their tags without overwriting existing records. CSV is for spreadsheets: importing it appends every row, even on repeat imports. Review missing tags before adding them, and confirm the currency for older CSVs that omit it.

## Shortcuts

For the [Siri AI Developer Preview](https://developer.apple.com/documentation/appintents/siri-ai-developer-preview), build with Xcode 27.3 or later and run a development-signed build on a supported iPhone or iPad running 27.3 or later. Internal TestFlight builds also qualify. `xcrun sirimetadataanalyzer /path/to/Sage.app --format preview` shows the tools in a build, not which ones Siri selected on the device.

To check discovery without writing to the ledger, open Syl and ask Siri “What bills are due in the next seven days in Syl?” For a purchase, try giving the name and amount directly before asking Siri to look up a receipt. Siri needs to find the receipt outside Syl; Syl's search covers only expenses already recorded.

**Edit Expense Details** groups category, date, and note into one input for Siri on iOS 27.3 and later. **Update Expense** keeps the individual fields for saved Shortcuts. Both change only the fields you supply; an empty note clears the existing note.

**Get Syl Ledger Context** returns the currency, categories, budgets, tags, and recent expenses as JSON. **Add Multiple Expenses** accepts an array such as:

```json
[{"name":"Coffee","amount":4.50,"category":"Wants"}]
```

Supply a stable UUID in `id` when retrying an import. Existing IDs are skipped, and invalid rows prevent the whole batch from being saved.
