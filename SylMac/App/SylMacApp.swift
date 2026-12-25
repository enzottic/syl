import SageKit
import SwiftUI

@main
struct SylMacApp: App {
    static let mainWindow = "main"

    @Environment(\.openWindow) private var openWindow
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @AppStorage("hasOpenedAppOnce") private var hasOpenedAppOnce = false
    @State private var router = AppRouter()
    @State private var cloudSync: CloudSyncMonitor
    @State private var agentServer: AgentServer
    private let services: AppServices

    init() {
        AppRelauncher.waitForPreviousInstance()
        // The monitor needs to know whether the store opened without iCloud.
        _ = SageModelContainer.shared
        let cloudSync = CloudSyncMonitor()
        let agentServer = AgentServer()
        services = AppServices()
        _cloudSync = State(initialValue: cloudSync)
        _agentServer = State(initialValue: agentServer)
        // Agents can use Syl with its window closed, so this doesn't wait for a view.
        if case .success(let container) = services.container {
            Task { await agentServer.start(container: container, cloudSync: cloudSync) }
        }
    }

    @ViewBuilder private var settings: some View {
        if hasOpenedAppOnce {
            AppRoot(services: services) { SettingsWindow() }
        } else {
            // AppRoot would start a second onboarding here.
            ContentUnavailableView {
                Label("Finish Setting Up Syl", systemImage: "gearshape")
            } description: {
                Text("Settings are available after setup.")
            } actions: {
                Button("Continue Setup") { openWindow(id: Self.mainWindow) }
            }
            .frame(width: 560, height: 600)
        }
    }

    var body: some Scene {
        Window("Syl", id: Self.mainWindow) {
            AppRoot(services: services) { MainWindow() }
                .environment(router)
                .environment(cloudSync)
                // The income keypad needs the extra height to fit without scrolling.
                .frame(minWidth: 760, minHeight: hasOpenedAppOnce ? 560 : 680)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    services.ledgerUpdates?.becameActive()
                }
        }
        .defaultSize(width: 1_080, height: 780)
        .commands { AppCommands(router: router, isSetUp: hasOpenedAppOnce) }
        .onChange(of: hasOpenedAppOnce) { _, completed in
            if completed { services.ledgerUpdates?.publish() }
        }
        // The window handles these requests, but it may be closed when one arrives.
        .onChange(of: NotificationDelegate.shared.dashboardRequested) { _, requested in
            if requested { openWindow(id: Self.mainWindow) }
        }
        .onChange(of: ExpenseOpenRequest.shared.expenseID) { _, id in
            if id != nil { openWindow(id: Self.mainWindow) }
        }

        Settings {
            settings
                .environment(router)
                .environment(agentServer)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Syl keeps syncing and serving agents with its window closed.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
