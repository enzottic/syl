import SwiftUI

@main
struct SageApp: App {
    @AppStorage("hasOpenedAppOnce") var hasOpenedAppOnce: Bool = false
    @Environment(\.scenePhase) var scenePhase
    
    private let services: AppServices
    private var ledgerUpdates: LedgerUpdates? { services.ledgerUpdates }

    @MainActor
    init() {
        Self.configureNavigationBarAppearance()
        services = AppServices()
    }

    var body: some Scene {
        WindowGroup {
            AppRoot(services: services) { RootTabView() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                ledgerUpdates?.becameActive()
            } else if phase == .background {
                ledgerUpdates?.enteredBackground()
            }
        }
        .onChange(of: hasOpenedAppOnce) { _, completed in
            if completed { ledgerUpdates?.publish() }
        }
    }
    
    private static func configureNavigationBarAppearance() {
        let appearance = UINavigationBarAppearance()
        
        let largeTitleFont = UIFont(name: "MomoTrustDisplay-Regular", size: 34) ?? .systemFont(ofSize: 34, weight: .bold)
        appearance.largeTitleTextAttributes = [
            .font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: largeTitleFont)
        ]
        
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
    }
}
