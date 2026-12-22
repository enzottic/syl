import Foundation

/// The iCloud database a Mac build was signed for. An iPhone build installed from Xcode uses Development.
public enum CloudKitEnvironment: String, Sendable {
    case development = "Development"
    case production = "Production"

    public static nonisolated var current: Self {
        (Bundle.main.object(forInfoDictionaryKey: "SylCloudKitEnvironment") as? String)
            .flatMap(Self.init(rawValue:)) ?? .production
    }
}
