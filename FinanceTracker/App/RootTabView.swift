import SwiftUI
import SwiftData
import SageKit

struct RootTabView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.modelContext) private var modelContext

    @State private var appRouter = AppRouter()
    @State private var whatsNewRelease: WhatsNewRelease?
    @State private var pendingEntries: [ExpenseEntryRequest] = []
    private let notifications = NotificationDelegate.shared
    private let expenseOpenRequest = ExpenseOpenRequest.shared

    private var tabSelection: Binding<SageTab> {
        Binding(get: { appRouter.selectedTab }, set: { tab in
            if tab == .addExpense {
                appRouter.addExpense()
            } else {
                appRouter.selectedTab = tab
            }
        })
    }

    var body: some View {
        @Bindable var appRouter = appRouter
        let isPad = appRouter.isPad

        TabView(selection: tabSelection) {
            Tab("Home", systemImage: "house", value: SageTab.home) {
                DashboardView()
            }

            Tab("Expenses", systemImage: "list.bullet", value: SageTab.expenses) {
                ExpensesView()
            }

            // Keep Settings as a real tab on every idiom: a sidebar-only entry point
            // disappears in compact iPad widths (Slide Over, narrow Split View).
            Tab("Settings", systemImage: "gear", value: SageTab.settings) {
                SettingsView()
            }

            Tab("Search", systemImage: "magnifyingglass", value: SageTab.search, role: isPad ? .search : nil) {
                SearchExpensesView()
            }

            if !isPad {
                Tab(value: SageTab.addExpense, role: .prominent) {
                    EmptyView()
                } label: {
                    Label {
                        Text("Add Expense")
                    } icon: {
                        Image(systemName: "plus")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.sageTint)
                    }
                }
                .accessibilityIdentifier("add-expense-button")
            }
        }
        .modifier(PlatformTabViewStyle(isPad: isPad))
        .tabViewSearchActivation(.searchTabSelection)
        .accessibilityIdentifier("main-tab-view")
        .sheet(item: $appRouter.entry, onDismiss: openPendingRequests) { request in
            AddExpenseSheet(expense: request.expense, receiptData: request.receiptData)
        }
        .sheet(item: $appRouter.editSheet, onDismiss: openPendingRequests) { expense in
            NavigationStack {
                EditExpenseView(expense: expense, presentation: .sheet)
            }
            .frame(idealWidth: 460, idealHeight: 730)
            .presentationSizing(.fitted)
            .presentationDragIndicator(.visible)
        }
        .overlay(alignment: .top) {
            ZStack {
                if let toast = appRouter.toast {
                    ToastPill(toast: toast)
                        .padding(.top, 60)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                        .task(id: toast.id) {
                            guard (try? await Task.sleep(for: .milliseconds(700))) != nil else { return }
                            AccessibilityNotification.Announcement("\(toast.accessibilityPrefix): \(toast.message)").post()
                        }
                }
            }
            .animation(
                reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.4),
                value: appRouter.toast == nil
            )
        }
        .sensoryFeedback(.success, trigger: appRouter.toast?.kind == .success) { _, isSuccess in isSuccess }
        .environment(appRouter)
        .background(.background)
        .tint(.sageTint)
        .onOpenURL(perform: openURL)
        .task {
            #if DEBUG
            // Lets fastlane/capture_duo_open.sh open a tab without UI automation, which folds the iPhone Duo simulator.
            let arguments = ProcessInfo.processInfo.arguments
            if let index = arguments.firstIndex(of: "-screenshot-tab"), arguments.indices.contains(index + 1) {
                let tabs: [String: SageTab] = ["home": .home, "expenses": .expenses, "settings": .settings]
                appRouter.selectedTab = tabs[arguments[index + 1]] ?? .home
                if arguments[index + 1] == "stats" {
                    appRouter.homePath = [.comparison(Calendar.current.dateInterval(of: .month, for: .now)!.start)]
                }
            }
            #endif
            if !notifications.dashboardRequested, expenseOpenRequest.expenseID == nil,
               appRouter.entry == nil, pendingEntries.isEmpty {
                whatsNewRelease = WhatsNewStore.releaseToPresent()
            }
            WhatsNewStore.markCurrentVersionSeen()
            openPendingRequests()
        }
        .onChange(of: notifications.dashboardRequested) { openPendingRequests() }
        .onChange(of: expenseOpenRequest.expenseID) { openPendingRequests() }
        .sheet(item: $whatsNewRelease, onDismiss: openPendingRequests) { release in
            WhatsNewSheet(release: release)
        }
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
            appRouter.entry = pendingEntries.removeFirst()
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

private struct PlatformTabViewStyle: ViewModifier {
    let isPad: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isPad {
            content.tabViewStyle(.sidebarAdaptable)
        } else {
            content
        }
    }
}


#Preview {
    RootTabView()
        .environmentInjection()
}
