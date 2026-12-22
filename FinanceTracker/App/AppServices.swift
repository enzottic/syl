import AppIntents
import SageKit
import SwiftData
import SwiftUI
import UserNotifications

extension EnvironmentValues {
    @Entry var relativeDateReference = Date.now
}

/// Everything Syl sets up once per launch, on every platform.
@MainActor
struct AppServices {
    let container: Result<ModelContainer, any Error>
    let configuration: AppConfiguration
    let ledgerUpdates: LedgerUpdates?

    init() {
        container = SageModelContainer.shared.flatMap { container in
            Result {
                #if DEBUG
                let context = ModelContext(container)
                MockDataSeeder.seed(into: context)
                try context.save()
                #endif
                return container
            }
        }
        configuration = AppConfiguration()
        let environment = ProcessInfo.processInfo.environment
        if case let .success(container) = container,
           environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" {
            #if DEBUG
            let recurringExpenses: RecurringExpenseCoordinator? = nil
            #else
            let recurringExpenses = RecurringExpenseCoordinator(
                modelContainer: container,
                cloudKitEnabled: SageModelContainer.supportsCloudSync && !SageModelContainer.isRunningWithoutCloudSync
            )
            #endif
            #if os(iOS)
            let send: (@MainActor (WatchSnapshot) -> Void)? = { WatchSnapshotSender.shared.sendUpdatedMonthlySnapshot(snapshot: $0) }
            #else
            let send: (@MainActor (WatchSnapshot) -> Void)? = nil
            #endif
            ledgerUpdates = LedgerUpdates(
                container: container, configuration: configuration, recurringExpenses: recurringExpenses,
                spotlight: environment["XCTestConfigurationFilePath"] == nil ? ExpenseSpotlightIndexer.shared : nil,
                send: send
            )
        } else {
            ledgerUpdates = nil
        }

        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared

        AppIntentDependencies.register(container: container)
        SageShortcutsProvider.updateAppShortcutParameters()
    }
}

struct MainAppPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] {
        [SageKitPackage.self]
    }
}
