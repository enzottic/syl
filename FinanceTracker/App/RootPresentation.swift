import SageKit
import SwiftData
import SwiftUI

extension View {
    /// Presents whatever the router, notifications, Siri or an opened file asks for, one at a time.
    func rootPresentation<Entry: View>(@ViewBuilder entry: @escaping (ExpenseEntryRequest) -> Entry) -> some View {
        modifier(RootPresentation(entrySheet: entry))
    }

    /// Also takes web links that arrive as a browsing activity, which `onOpenURL` ignores: universal links on the Mac
    /// and Handoff.
    func onOpenLink(perform action: @escaping (URL) -> Void) -> some View {
        onOpenURL(perform: action)
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                if let url = activity.webpageURL { action(url) }
            }
    }
}

extension EnvironmentValues {
    /// Split links opened before setup was done, for the main interface to take and open.
    @Entry var heldSplitLinks: Binding<[URL]> = .constant([])
}

private struct RootPresentation<Entry: View>: ViewModifier {
    @Environment(AppRouter.self) private var appRouter
    @Environment(LedgerUpdates.self) private var ledgerUpdates: LedgerUpdates?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.heldSplitLinks) private var heldSplitLinks

    @ViewBuilder let entrySheet: (ExpenseEntryRequest) -> Entry

    @State private var whatsNewRelease: WhatsNewRelease?
    @State private var pendingEntries: [ExpenseEntryRequest] = []
    private let notifications = NotificationDelegate.shared
    private let expenseOpenRequest = ExpenseOpenRequest.shared

    func body(content: Content) -> some View {
        @Bindable var appRouter = appRouter
        content
            .sheet(item: $appRouter.entry, onDismiss: openPendingRequests, content: entrySheet)
            .sheet(item: $appRouter.editSheet, onDismiss: openPendingRequests) { expense in
                NavigationStack {
                    EditExpenseView(expense: expense, presentation: .sheet)
                }
                #if os(iOS)
                .frame(idealWidth: 460, idealHeight: 730)
                #endif
                .macSheetSize(width: 480, height: 540)
                .presentationSizing(.fitted)
                .presentationDragIndicator(.visible)
            }
            .onOpenLink(perform: openURL)
            .onChange(of: heldSplitLinks.wrappedValue, initial: true) { _, links in
                guard !links.isEmpty else { return }
                heldSplitLinks.wrappedValue = []
                links.forEach(openURL)
            }
            .task {
                if !notifications.dashboardRequested, expenseOpenRequest.expenseID == nil,
                   appRouter.entry == nil, pendingEntries.isEmpty {
                    whatsNewRelease = WhatsNewStore.releaseToPresent()
                }
                WhatsNewStore.markCurrentVersionSeen()
                openPendingRequests()
            }
            .onChange(of: ledgerUpdates?.revision) { closeEditSheetIfDeleted() }
            .onChange(of: notifications.dashboardRequested) { openPendingRequests() }
            .onChange(of: expenseOpenRequest.expenseID) { openPendingRequests() }
            .sheet(item: $whatsNewRelease, onDismiss: openPendingRequests) { release in
                WhatsNewSheet(release: release)
            }
    }

    private func closeEditSheetIfDeleted() {
        guard let expense = appRouter.editSheet, (try? modelContext.stillContains(expense)) == false else { return }
        appRouter.editSheet = nil
        appRouter.showToast(SageToast(message: ExpenseStore.WriteError.expenseNotFound.localizedDescription, kind: .error))
    }

    private func openURL(_ url: URL) {
        if url.isFileURL {
            do {
                // Read while the security-scoped URL is valid, but never replace an open draft.
                let data = try ReceiptImageImport.loadData(from: url)
                pendingEntries.append(ExpenseEntryRequest(receiptData: data))
            } catch {
                appRouter.showToast(SageToast(message: "Syl could not open that receipt image.", kind: .error))
            }
        } else if ExpenseSplit.isLink(url) {
            do {
                let split = try ExpenseSplit(link: url)
                let isWaiting = pendingEntries.contains { $0.split == split } || appRouter.entry?.split == split
                if !isWaiting { pendingEntries.append(ExpenseEntryRequest(split: split)) }
            } catch {
                appRouter.showToast(SageToast(message: error.localizedDescription, kind: .error))
            }
        } else if (url.scheme == "sage" || url.scheme == "sage-dev"), url.host == "add-expense",
                  appRouter.entry == nil, pendingEntries.isEmpty {
            pendingEntries.append(ExpenseEntryRequest())
        }
        openPendingRequests()
    }

    private func openPendingRequests() {
        guard appRouter.entry == nil, whatsNewRelease == nil else { return }
        if !pendingEntries.isEmpty {
            guard appRouter.editSheet == nil else { return }
            let entry = pendingEntries.removeFirst()
            if let split = entry.split,
               (try? ExpenseStore(modelContainer: modelContext.container).containsEveryShare(of: split)) == true {
                appRouter.showToast(SageToast(message: "Already added", kind: .success))
                openPendingRequests()
            } else {
                appRouter.entry = entry
            }
            return
        }
        if notifications.dashboardRequested {
            notifications.dashboardRequested = false
            appRouter.navigate(to: .home)
        }
        guard let id = expenseOpenRequest.expenseID else { return }
        expenseOpenRequest.expenseID = nil
        do {
            let store = ExpenseStore(modelContainer: modelContext.container)
            guard let expense = try store.fetchExpenses(with: [id]).first else {
                throw ExpenseStore.WriteError.expenseNotFound
            }
            appRouter.navigate(to: .expenses(expense.date, opening: expense))
        } catch {
            appRouter.showToast(SageToast(message: error.localizedDescription, kind: .error))
        }
    }
}
