import Foundation
import SwiftData
import Synchronization

public enum SageModelContainer {
    public enum Purpose: Sendable {
        case app
        case test
        case preview
        case previewEmpty
    }

    public enum Error: LocalizedError, Equatable {
        case appGroupUnavailable
        case unavailableWithoutCloudSync(NSError)

        public var errorDescription: String? {
            switch self {
            case .appGroupUnavailable:
                return "The shared app storage is unavailable."
            case let .unavailableWithoutCloudSync(error):
                return error.localizedDescription
            }
        }
    }

    public nonisolated static let appGroupIdentifier = "group.me.enzottic.SageAppGroup"
    #if DEBUG
    public nonisolated static let supportsCloudSync = false
    #else
    public nonisolated static let supportsCloudSync = true
    #endif

    @MainActor
    public static let shared: Result<ModelContainer, any Swift.Error> = Result {
        try make(for: .app)
    }

    public static nonisolated func make(for purpose: Purpose = .app) throws -> ModelContainer {
        UIColorValueTransformer.register()

        let schema = Schema(versionedSchema: SageSchemaV10.self)
        let container: ModelContainer
        do {
            container = try openContainer(schema: schema, configuration: configuration(for: purpose, schema: schema))
            if case .app = purpose, supportsCloudSync {
                isCloudSyncPaused = false
            }
        } catch where purpose == .app && supportsCloudSync && isCloudSyncPaused {
            do {
                container = try openContainer(schema: schema, configuration: appConfiguration(schema: schema, cloudKit: false))
                openedWithoutCloudSync.withLock { $0 = true }
            } catch {
                throw Error.unavailableWithoutCloudSync(error as NSError)
            }
        }

        return container
    }

    /// Allows a local fallback after the user opts in. Each launch still tries iCloud first.
    public nonisolated static var isCloudSyncPaused: Bool {
        get { UserDefaults(suiteName: appGroupIdentifier)?.bool(forKey: cloudSyncPausedKey) ?? false }
        set { UserDefaults(suiteName: appGroupIdentifier)?.set(newValue, forKey: cloudSyncPausedKey) }
    }

    /// Another process can clear `isCloudSyncPaused` while this one is still running offline.
    public nonisolated static var isRunningWithoutCloudSync: Bool {
        openedWithoutCloudSync.withLock { $0 }
    }

    private nonisolated static let openedWithoutCloudSync = Mutex(false)
    private nonisolated static let cloudSyncPausedKey = "cloudSyncPausedAfterStoreFailure"

    private static nonisolated func openContainer(schema: Schema, configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(for: schema, migrationPlan: SageSchemaMigrationPlan.self, configurations: [configuration])
    }

    private static nonisolated func configuration(
        for purpose: Purpose,
        schema: Schema
    ) throws -> ModelConfiguration {
        switch purpose {
        case .test, .preview, .previewEmpty:
            return ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: true,
                cloudKitDatabase: .none
            )
        case .app:
            return try appConfiguration(schema: schema)
        }
    }

    private static nonisolated func appConfiguration(
        schema: Schema,
        cloudKit: Bool = true
    ) throws -> ModelConfiguration {
        guard let groupURL = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) else {
            throw Error.appGroupUnavailable
        }

        #if DEBUG
        return ModelConfiguration(
            "SageDev",
            schema: schema,
            url: groupURL.appending(path: "SageDev.sqlite"),
            cloudKitDatabase: .none
        )
        #else
        let storeURL = groupURL.appending(path: "Sage.sqlite")
        return ModelConfiguration(
            schema: schema,
            url: storeURL,
            cloudKitDatabase: cloudKit ? .automatic : .none
        )
        #endif
    }
}
