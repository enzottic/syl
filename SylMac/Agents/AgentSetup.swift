import Foundation

/// The configuration an agent needs to reach Syl through the helper inside the app.
enum AgentSetup: String, CaseIterable, Identifiable {
    case claudeCode = "Claude Code"
    case json = "Other Agents"

    var id: Self { self }

    static let helperURL = Bundle.main.bundleURL.appending(path: "Contents/Helpers/syl-mcp")

    /// macOS runs a downloaded app from a temporary path until it's moved, so its helper's path won't last.
    static let isHelperPathTemporary = helperURL.path.contains("/AppTranslocation/")

    #if DEBUG
    private static let arguments = ["--dev"]
    #else
    private static let arguments: [String] = []
    #endif

    func snippet(helperPath: String = helperURL.path) -> String {
        switch self {
        case .claudeCode:
            let quotedPath = "'" + helperPath.replacing("'", with: #"'\''"#) + "'"
            return (["claude mcp add --scope user syl --", quotedPath] + Self.arguments).joined(separator: " ")
        case .json:
            let configuration = ["mcpServers": ["syl": Server(command: helperPath, args: Self.arguments)]]
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            return (try? encoder.encode(configuration)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        }
    }

    private struct Server: Encodable {
        let command: String
        let args: [String]
    }
}
