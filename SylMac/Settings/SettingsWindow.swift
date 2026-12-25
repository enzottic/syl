import SwiftUI

struct SettingsWindow: View {
    // The main window's router would show and announce every message in both windows.
    @State private var router = AppRouter()
    @State private var activeDataOperation: DataDeletion?

    var body: some View {
        TabView {
            tab(.appearance) { AppearanceSettingsSection() }
            tab(.budget) { BudgetSettingsSection() }
            tab(.notifications) { NotificationsSettingsSection() }
            Tab("Agents", systemImage: "sparkles") { AgentAccessView() }
            tab(.backup) { ExpenseBackupSettingsSection() }
            Tab("Data", systemImage: "externaldrive") {
                SageList { DataDeletionSection(activeDataOperation: $activeDataOperation) }
                    .gradientBackground()
            }
        }
        .toastOverlay()
        .environment(router)
        .tint(.sageTint)
        .frame(width: 560, height: 600)
    }

    private func tab(_ page: SettingsPage, @ViewBuilder content: () -> some View) -> some TabContent<Never> {
        Tab(page.rawValue, systemImage: page.icon, content: content)
    }
}

#Preview {
    SettingsWindow()
        .environment(AgentServer())
        .environmentInjection()
}
