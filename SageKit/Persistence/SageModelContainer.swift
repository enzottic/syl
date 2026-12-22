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
        get { sharedDefaults?.bool(forKey: cloudSyncPausedKey) ?? false }
        set { sharedDefaults?.set(newValue, forKey: cloudSyncPausedKey) }
    }

    /// Another process can clear `isCloudSyncPaused` while this one is still running offline.
    public nonisolated static var isRunningWithoutCloudSync: Bool {
        openedWithoutCloudSync.withLock { $0 }
    }

    private nonisolated static var sharedDefaults: UserDefaults? {
        #if os(macOS)
        .standard
        #else
        UserDefaults(suiteName: appGroupIdentifier)
        #endif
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
        let directory = try storeDirectory()

        #if DEBUG
        return ModelConfiguration(
            "SageDev",
            schema: schema,
            url: directory.appending(path: "SageDev.sqlite"),
            cloudKitDatabase: .none
        )
        #else
        let storeURL = directory.appending(path: storeFilename)
        return ModelConfiguration(
            schema: schema,
            url: storeURL,
            cloudKitDatabase: cloudKit ? .automatic : .none
        )
        #endif
    }

    private static nonisolated func storeDirectory() throws -> URL {
        #if os(macOS)
        let directory = URL.applicationSupportDirectory.appending(path: "Syl", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
        #else
        guard let groupURL = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) else {
            throw Error.appGroupUnavailable
        }
        return groupURL
        #endif
    }

    #if !DEBUG
    /// A Mac can switch between iCloud environments, and their records must never mix in one store.
    private static nonisolated var storeFilename: String {
        #if os(macOS)
        CloudKitEnvironment.current == .development ? "Syl-Development.sqlite" : "Syl.sqlite"
        #else
        "Sage.sqlite"
        #endif
    }
    #endif
}
