import SwiftUI
import SageKit

struct WhatsNewFeature: Identifiable, Hashable {
    let icon: String
    let title: String
    let description: String
    var tint: Color = .sage

    var id: String { "\(icon)-\(title)" }
}

struct WhatsNewRelease: Identifiable, Hashable {
    let version: String
    var intro: String? = nil
    let features: [WhatsNewFeature]

    var id: String { version }
}

enum WhatsNewCatalog {
    static let releases: [WhatsNewRelease] = []

    static func release(for version: String) -> WhatsNewRelease? {
        releases.first { $0.version == version }
    }
}

enum WhatsNewStore {
    private static let lastSeenVersionKey = "lastSeenWhatsNewVersion"

    private static var defaults: UserDefaults { SagePreferences.defaults }

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    /// Mark the release seen on presentation so swiping the sheet away counts too.
    static func releaseToPresent() -> WhatsNewRelease? {
        let current = currentVersion
        guard defaults.string(forKey: lastSeenVersionKey) != current else { return nil }

        guard let release = WhatsNewCatalog.release(for: current) else {
            markCurrentVersionSeen()
            return nil
        }
        return release
    }

    /// Onboarding also marks the version seen: new users haven't upgraded.
    static func markCurrentVersionSeen() {
        defaults.set(currentVersion, forKey: lastSeenVersionKey)
    }
}
