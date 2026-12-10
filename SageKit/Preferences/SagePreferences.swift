import Foundation

/// The app and its extensions use one preferences store per build environment.
public enum SagePreferences {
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

    /// Shared preference keys read across the app, widgets, and intents.
    public enum Keys {
        public static let totalMonthlyIncome = "totalMonthlyIncome"
        public static let needsPercent = "needsPercent"
        public static let wantsPercent = "wantsPercent"
        public static let savingsPercent = "savingsPercent"
        public static let needsColor = "categoryColorNeeds"
        public static let wantsColor = "categoryColorWants"
        public static let savingsColor = "categoryColorSavings"
    }
}
