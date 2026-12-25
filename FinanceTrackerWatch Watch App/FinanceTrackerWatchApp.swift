import SwiftUI

@main
struct FinanceTrackerWatch_Watch_AppApp: App {
    @State private var snapshotManager = SnapshotManager.shared
    private let connectivity = WatchSnapshotReceiver.shared

    init() {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-watch-preview") {
            SnapshotManager.shared.showPreview()
        }
        #endif
    }
    
    var body: some Scene {
        WindowGroup {
            SageDashboardView()
                .environment(snapshotManager)
        }
    }
}
