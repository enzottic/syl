import SwiftUI

struct MainWindow: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.relativeDateReference) private var referenceDate

    private var selection: Binding<SidebarItem?> {
        Binding { router.sidebarItem } set: { if let item = $0 { router.sidebarItem = item } }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: selection) {
                sidebarRows([.home, .expenses, .search])
                Section("Manage") { sidebarRows([.recurring, .tags]) }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 280)
            .safeAreaInset(edge: .bottom) { CloudSyncLabel() }
        } detail: {
            Group {
                switch router.sidebarItem {
                case .home: DashboardView()
                case .expenses: ExpensesView()
                case .search: SearchExpensesView()
                case .recurring: NavigationStack { RecurringExpensesSettingsSection() }
                case .tags: NavigationStack { TagsSettingsSection(month: referenceDate) }
                }
            }
            .toastOverlay()
        }
        .rootPresentation { request in
            if let split = request.split {
                AcceptSplitView(split: split)
            } else {
                AddExpenseView(request: request)
            }
        }
        .tint(.sageTint)
    }

    private func sidebarRows(_ items: [SidebarItem]) -> some View {
        ForEach(items, id: \.self) { item in
            Label(item.title, systemImage: item.symbol)
        }
    }
}

#Preview {
    MainWindow()
        .environment(CloudSyncMonitor())
        .environmentInjection()
}
