import CoreText
import SwiftUI

@main
struct FinanceTrackerWatch_Watch_AppApp: App {
    @State private var snapshotManager = SnapshotManager.shared
    private let connectivity = WatchSnapshotReceiver.shared

    init() {
        if let fontURL = Bundle.main.url(forResource: "MomoTrustDisplay-Regular", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil)
        }
        #if DEBUG
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-watch-preview") {
            SnapshotManager.shared.updateSnapshot(to: .preview)
        }
        #endif
        #endif
    }
    
    var body: some Scene {
        WindowGroup {
            SageDashboardView()
                .environment(snapshotManager)
        }
    }
}
