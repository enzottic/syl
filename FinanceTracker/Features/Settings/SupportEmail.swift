import Darwin
import Foundation

enum SupportEmail {
    static var feedbackURL: URL? {
        url(subject: "Syl Feedback", includeBuild: true, detail: deviceModel)
    }

    static func url(subject: String, includeBuild: Bool, detail: String) -> URL? {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        let appVersion = includeBuild ? "\(version) (\(build))" : version
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = "contact@getsyl.app"
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: "\n\n\n--- Please do not remove the info below ---\nSyl \(appVersion) · \(system) · \(detail)")
        ]
        return components.url
    }

    private static var system: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        #if os(macOS)
        let name = "macOS"
        #else
        let name = "iOS"
        #endif
        return "\(name) \(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }

    private static var deviceModel: String {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? "Simulator"
        #else
        var size = 0
        #if os(macOS)
        let key = "hw.model"
        #else
        let key = "hw.machine"
        #endif
        sysctlbyname(key, nil, &size, nil, 0)
        var machine = [CChar](repeating: 0, count: size)
        sysctlbyname(key, &machine, &size, nil, 0)
        return String(cString: machine)
        #endif
    }
}
