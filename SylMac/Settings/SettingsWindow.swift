import SwiftUI

struct SettingsWindow: View {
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
