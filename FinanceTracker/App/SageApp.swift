import SwiftUI
import SwiftData
import AppIntents
import SageKit
import UserNotifications

extension EnvironmentValues {
    @Entry var relativeDateReference = Date.now
}

@main
struct SageApp: App {
    @AppStorage("hasOpenedAppOnce") var hasOpenedAppOnce: Bool = false
    @Environment(\.scenePhase) var scenePhase
    
    @State private var appConfiguration: AppConfiguration
    
    private let containerResult: Result<ModelContainer, any Error>
    private let ledgerUpdates: LedgerUpdates?
    
    @MainActor
    init() {
        Self.configureNavigationBarAppearance()

        let containerResult = SageModelContainer.shared.flatMap { container in
            Result {
                #if DEBUG
                let context = ModelContext(container)
                MockDataSeeder.seed(into: context)
                try context.save()
                #endif
                return container
            }
        }
        self.containerResult = containerResult
        let appConfiguration = AppConfiguration()
        _appConfiguration = State(initialValue: appConfiguration)
        let environment = ProcessInfo.processInfo.environment
        if case let .success(container) = containerResult,
           environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" {
            #if DEBUG
            let recurringExpenses: RecurringExpenseCoordinator? = nil
            #else
            let recurringExpenses = RecurringExpenseCoordinator(
                modelContainer: container,
                cloudKitEnabled: SageModelContainer.supportsCloudSync && !SageModelContainer.isRunningWithoutCloudSync
            )
            #endif
            ledgerUpdates = LedgerUpdates(
                container: container, configuration: appConfiguration, recurringExpenses: recurringExpenses,
                spotlight: environment["XCTestConfigurationFilePath"] == nil ? ExpenseSpotlightIndexer.shared : nil
            )
        } else {
            ledgerUpdates = nil
        }

        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared

        AppIntentDependencies.register(container: containerResult)
        SageShortcutsProvider.updateAppShortcutParameters()
    }
    
    var body: some Scene {
        WindowGroup {
            switch containerResult {
            case let .success(container):
                mainContent
                    .modelContainer(container)
            case let .failure(error):
                DataStoreRecoveryView(error: error)
            }
        }
        .environment(appConfiguration)
        .environment(ledgerUpdates)
        .environment(\.relativeDateReference, ledgerUpdates?.referenceDate ?? .now)
        .environment(\.categoryColors, appConfiguration.categoryColors)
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
    
    private var mainContent: some View {
        AppRoot(hasOpenedAppOnce: $hasOpenedAppOnce)
            .textCase(nil)
            .fontDesign(.rounded)
            .preferredColorScheme(appConfiguration.selectedAppearance.colorScheme)
            .task {
                // Local notifications deliver while suspended; this only replenishes the horizon.
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(3_600)) } catch { return }
                    ledgerUpdates?.refreshReminders()
                }
            }
            .onChange(of: appConfiguration.hasCompletedSetupOnAnotherDevice, initial: true) { _, completed in
                if !hasOpenedAppOnce, completed {
                    WhatsNewStore.markCurrentVersionSeen()
                    hasOpenedAppOnce = true
                }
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

private struct AppRoot: View {
    @Binding var hasOpenedAppOnce: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isFinishing = false
    private let liftDuration = 0.48

    var body: some View {
        ZStack {
            // Lay out the dashboard under the rising panel, keeping it inert until the fade ends.
            if hasOpenedAppOnce {
                RootTabView()
                    .allowsHitTesting(!isFinishing)
                    .accessibilityHidden(isFinishing)
            }
            if !hasOpenedAppOnce || isFinishing {
                OnboardingView(isFinishing: isFinishing, onFinish: finishOnboarding)
                    .animation(.easeInOut(duration: liftDuration), value: isFinishing)
                    .opacity(isFinishing ? 0 : 1)
            }
        }
    }

    private func finishOnboarding() {
        if !reduceMotion {
            withAnimation(.easeOut(duration: 0.32).delay(liftDuration)) {
                isFinishing = true
            } completion: {
                isFinishing = false
            }
        }
        hasOpenedAppOnce = true
    }
}

private struct DataStoreRecoveryView: View {
    let error: any Swift.Error

    @Environment(\.openURL) private var openURL
    @State private var hasPausedCloudSync = false

    private var fallbackAlsoFailed: Bool {
        if case .unavailableWithoutCloudSync = error as? SageModelContainer.Error { return true }
        return false
    }

    private var canPauseCloudSync: Bool { SageModelContainer.supportsCloudSync && !fallbackAlsoFailed }

    private var errorCode: String {
        var error = error as NSError
        if case let .unavailableWithoutCloudSync(underlying) = self.error as? SageModelContainer.Error {
            error = underlying
        }
        return "\(error.domain) \(error.code)"
    }

    private var supportURL: URL? {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = "contact@getsyl.app"
        components.queryItems = [
            URLQueryItem(name: "subject", value: "Syl can't open its data"),
            URLQueryItem(name: "body", value: "\n\n\n--- Please do not remove the info below ---\nSyl \(version) · iOS \(UIDevice.current.systemVersion) · \(errorCode)")
        ]
        return components.url
    }

    var body: some View {
        ContentUnavailableView {
            Label("Your data could not open", systemImage: "externaldrive.badge.exclamationmark")
        } description: {
            VStack(spacing: 12) {
                if hasPausedCloudSync {
                    Text("Close Syl from the App Switcher and open it again. Syl will open your data without iCloud sync, and try iCloud again each time it opens.")
                } else if fallbackAlsoFailed {
                    Text("Syl couldn't open your data, even without iCloud sync. Contact support so we can help you get it back.")
                } else {
                    Text("Check that your device has free storage, then close Syl and open it again.")
                }
                Text("Don't delete Syl. Deleting the app removes data that hasn't synced to iCloud.")
                    .fontWeight(.semibold)
                Text("Error: \(errorCode)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        } actions: {
            if canPauseCloudSync && !hasPausedCloudSync {
                Button("Open Without iCloud Sync") {
                    SageModelContainer.isCloudSyncPaused = true
                    hasPausedCloudSync = true
                }
                .buttonStyle(.borderedProminent)
            }
            if let supportURL {
                Button("Contact Support") { openURL(supportURL) }
            }
        }
    }
}

struct MainAppPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] {
        [SageKitPackage.self]
    }
}
