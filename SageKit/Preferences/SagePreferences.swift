import Foundation

/// The app and its extensions use one preferences store per build environment.
public enum SagePreferences {
    public enum SyncedKey: String, CaseIterable, Sendable {
        case appearance, totalMonthlyIncome, needsPercent, wantsPercent, savingsPercent
        case smartTaggingMode, hasCompletedSetup, ledgerCurrency

        public var storageKey: String {
            self == .ledgerCurrency ? LedgerCurrency.storageKey : rawValue
        }

        public static let allocation: Set<Self> = [.needsPercent, .wantsPercent, .savingsPercent]
    }

    #if DEBUG
    public static let suiteName = "group.me.enzottic.SageAppGroup.dev"
    #else
    public static let suiteName = "group.me.enzottic.SageAppGroup"
    #endif

    public static let defaults: UserDefaults = {
        let environment = ProcessInfo.processInfo.environment
        if environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
            return UserDefaults(suiteName: "Sage.Isolated.\(UUID().uuidString)")!
        }
        #if os(macOS)
        // The Mac app has no extensions to share an app group with.
        return .standard
        #else
        return UserDefaults(suiteName: suiteName) ?? .standard
        #endif
    }()

    /// Shared preference keys read across the app, widgets, and intents.
    public enum Keys {
        public static let totalMonthlyIncome = SyncedKey.totalMonthlyIncome.storageKey
        public static let needsPercent = SyncedKey.needsPercent.storageKey
        public static let wantsPercent = SyncedKey.wantsPercent.storageKey
        public static let savingsPercent = SyncedKey.savingsPercent.storageKey
        public static let needsColor = "categoryColorNeeds"
        public static let wantsColor = "categoryColorWants"
        public static let savingsColor = "categoryColorSavings"
    }
}
