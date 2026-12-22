import Foundation

public struct BridgeConnectionConfig: Codable, Equatable, Sendable {
    public let version: Int?
    public let bundleIdentifier: String?
    public let environment: String?
    public let url: String
    public let healthURL: String?
    public let port: UInt16?
    public let token: String
    public let pid: Int32?

    public init(
        version: Int? = 1,
        bundleIdentifier: String? = nil,
        environment: String? = nil,
        url: String,
        healthURL: String? = nil,
        port: UInt16? = nil,
        token: String,
        pid: Int32? = nil
    ) {
        self.version = version
        self.bundleIdentifier = bundleIdentifier
        self.environment = environment
        self.url = url
        self.healthURL = healthURL
        self.port = port
        self.token = token
        self.pid = pid
    }

    public var resolvedHealthURL: URL? {
        if let healthURL, let parsed = URL(string: healthURL) {
            return parsed
        }
        guard var components = URLComponents(string: url) else { return nil }
        components.path = "/health"
        components.query = nil
        return components.url
    }

    public var resolvedMCPURL: URL? {
        URL(string: url)
    }
}

public struct BridgeDiscoveryOptions: Equatable, Sendable {
    public var useDevBridge: Bool
    public var explicitConfigPath: String?
    public var allowAutoLaunch: Bool
    public var checkOnly: Bool

    public init(
        useDevBridge: Bool = false,
        explicitConfigPath: String? = nil,
        allowAutoLaunch: Bool = true,
        checkOnly: Bool = false
    ) {
        self.useDevBridge = useDevBridge
        self.explicitConfigPath = explicitConfigPath
        self.allowAutoLaunch = allowAutoLaunch
        self.checkOnly = checkOnly
    }

    public static func parse(arguments: [String], environment: [String: String] = ProcessInfo.processInfo.environment) throws -> BridgeDiscoveryOptions {
        var options = BridgeDiscoveryOptions(
            useDevBridge: environment["SYL_MCP_DEV"] == "1" || environment["SYL_MCP_DEV"]?.lowercased() == "true"
        )
        var index = 0
        while index < arguments.count {
            let arg = arguments[index]
            switch arg {
            case "--dev":
                options.useDevBridge = true
            case "--no-launch":
                options.allowAutoLaunch = false
            case "--check":
                options.checkOnly = true
            case "--config":
                let next = index + 1
                guard next < arguments.count else {
                    throw DiscoveryError.invalidArgument("--config requires a file path.")
                }
                options.explicitConfigPath = arguments[next]
                index += 1
            case "-h", "--help":
                throw DiscoveryError.helpRequested
            default:
                throw DiscoveryError.invalidArgument("Unknown argument '\(arg)'. Run with --help for usage.")
            }
            index += 1
        }
        return options
    }
}

public enum DiscoveryError: LocalizedError, Equatable {
    case helpRequested
    case invalidArgument(String)
    case missingConfig(String)
    case invalidConfig(String)
    case bridgeUnreachable(String)
    case responseLost(String)

    public var errorDescription: String? {
        switch self {
        case .helpRequested:
            return """
            Usage: syl-mcp [--dev] [--no-launch] [--config <path>] [--check]

            Bridges stdio MCP clients (Claude Desktop, Claude Code, Codex, Cursor, T3 Code)
            to the Syl Mac app over authenticated loopback HTTP.

            Options:
              --dev            Connect to Syl Dev (local-only debug store)
              --no-launch      Do not auto-launch Syl if it is not running
              --config <path>  Read connection.json from a specific path
              --check          Verify connectivity and print its health JSON, then exit
              -h, --help       Show this help text

            Environment overrides:
              SYL_MCP_URL      Explicit MCP endpoint URL (e.g. http://127.0.0.1:48173/mcp)
              SYL_MCP_TOKEN    Explicit bearer token
              SYL_MCP_DEV=1    Same as --dev
            """
        case .invalidArgument(let msg): return msg
        case .missingConfig(let path):
            return "Could not find Syl's connection file at \(path). Open Syl on this Mac first."
        case .invalidConfig(let reason):
            return "Invalid Syl connection configuration: \(reason)"
        case .bridgeUnreachable(let reason):
            return "Could not reach Syl: \(reason)"
        case .responseLost(let reason):
            return "Syl received the request but didn't answer: \(reason) Any changes may already be saved, so check the ledger before trying again."
        }
    }
}

public struct BridgeDiscovery: Sendable {
    public static let productionBundleID = "me.enzottic.FinanceTracker"
    public static let developmentBundleID = "me.enzottic.FinanceTracker-debug"

    public let homeDirectory: URL
    public let environment: [String: String]
    let executableURL: URL?

    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        executableURL: URL? = Bundle.main.executableURL
    ) {
        self.homeDirectory = homeDirectory
        self.environment = environment
        self.executableURL = executableURL
    }

    public func bundleIdentifier(useDevBridge: Bool) -> String {
        useDevBridge ? Self.developmentBundleID : Self.productionBundleID
    }

    public func defaultConfigURL(useDevBridge: Bool) -> URL {
        let filename = useDevBridge ? "connection-dev.json" : "connection.json"
        return homeDirectory
            .appendingPathComponent(".syl-bridge", isDirectory: true)
            .appendingPathComponent(filename, isDirectory: false)
    }

    public func loadConfig(options: BridgeDiscoveryOptions) throws -> BridgeConnectionConfig {
        if let envURL = environment["SYL_MCP_URL"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !envURL.isEmpty {
            let envToken = environment["SYL_MCP_TOKEN"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !envToken.isEmpty else {
                throw DiscoveryError.invalidConfig("SYL_MCP_URL is set but SYL_MCP_TOKEN is empty.")
            }
            guard URL(string: envURL) != nil else {
                throw DiscoveryError.invalidConfig("SYL_MCP_URL is not a valid URL.")
            }
            return BridgeConnectionConfig(url: envURL, token: envToken)
        }

        let configURL: URL
        if let explicitPath = options.explicitConfigPath {
            configURL = URL(fileURLWithPath: (explicitPath as NSString).expandingTildeInPath)
        } else {
            configURL = defaultConfigURL(useDevBridge: options.useDevBridge)
        }

        guard FileManager.default.fileExists(atPath: configURL.path) else {
            throw DiscoveryError.missingConfig(configURL.path)
        }

        let data = try Data(contentsOf: configURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            let config = try decoder.decode(BridgeConnectionConfig.self, from: data)
            guard config.resolvedMCPURL != nil else {
                throw DiscoveryError.invalidConfig("Malformed 'url' in \(configURL.path).")
            }
            guard !config.token.isEmpty else {
                throw DiscoveryError.invalidConfig("Empty 'token' in \(configURL.path).")
            }
            return config
        } catch let error as DiscoveryError {
            throw error
        } catch {
            throw DiscoveryError.invalidConfig("Could not decode \(configURL.path): \(error.localizedDescription)")
        }
    }

    /// The folder holding `Syl.app` when running from `Syl.app/Contents/Helpers/syl-mcp`.
    private var enclosingFolder: URL? {
        executableURL.map {
            $0.resolvingSymlinksInPath()
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        }
    }

    /// The helper's own app comes first, then installed copies: the iPhone app shares the Mac app's bundle identifier.
    func launchArguments(useDevBridge: Bool, isInstalled: (URL) -> Bool) -> [String] {
        let name = useDevBridge ? "Syl Dev.app" : "Syl.app"
        let folders = [enclosingFolder, URL(fileURLWithPath: "/Applications"), homeDirectory.appendingPathComponent("Applications")]
        // `-g` launches without stealing focus from the user's terminal or AI client.
        if let app = folders.compactMap({ $0?.appendingPathComponent(name) }).first(where: isInstalled) {
            return ["-g", app.path]
        }
        return ["-g", "-b", bundleIdentifier(useDevBridge: useDevBridge)]
    }

    public func launchBridgeApp(useDevBridge: Bool) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = launchArguments(useDevBridge: useDevBridge) {
            FileManager.default.fileExists(atPath: $0.path)
        }
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try? process.run()
        process.waitUntilExit()
    }
}
