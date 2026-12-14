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
        return UserDefaults(suiteName: suiteName) ?? .standard
    }()

}
