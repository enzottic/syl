import SwiftUI
import SageKit

struct RootTabView: View {
    @State private var appRouter = AppRouter()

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
        let isWide = appRouter.isWide

        TabView(selection: tabSelection) {
            Tab("Home", systemImage: "house", value: SageTab.home) {
                DashboardView()
            }

            Tab("Expenses", systemImage: "list.bullet", value: SageTab.expenses) {
                ExpensesView()
            }

            Tab("Settings", systemImage: "gear", value: SageTab.settings) {
                SettingsView()
            }

            Tab("Search", systemImage: "magnifyingglass", value: SageTab.search, role: isWide ? .search : nil) {
                SearchExpensesView()
            }

            if !isWide {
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
        .tabViewStyle(.tabBarOnly)
        .tabViewSearchActivation(.searchTabSelection)
        .accessibilityIdentifier("main-tab-view")
        .background {
            if !isWide { ProminentTabAction { appRouter.addExpense() } }
        }
        .toastOverlay()
        .rootPresentation { request in
            AddExpenseSheet(expense: request.expense, receiptData: request.receiptData)
        }
        .environment(appRouter)
        .background(.background)
        .tint(.sageTint)
        #if DEBUG
        .task {
            // Lets fastlane/capture_duo_open.sh open a tab without UI automation, which folds the iPhone Duo simulator.
            let arguments = ProcessInfo.processInfo.arguments
            if let index = arguments.firstIndex(of: "-screenshot-tab"), arguments.indices.contains(index + 1) {
                let tabs: [String: SageTab] = ["home": .home, "expenses": .expenses, "settings": .settings]
                appRouter.selectedTab = tabs[arguments[index + 1]] ?? .home
                if arguments[index + 1] == "stats" {
                    appRouter.homePath = [.comparison(Calendar.current.dateInterval(of: .month, for: .now)!.start)]
                }
            }
        }
        #endif
    }
}

#Preview {
    RootTabView()
        .environmentInjection()
}
