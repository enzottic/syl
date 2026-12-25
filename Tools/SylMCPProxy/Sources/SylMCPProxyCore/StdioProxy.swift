import Foundation

public struct BridgeHTTPClient: Sendable {
    private let session: URLSession

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            // Tagging a large batch with the on-device model can take minutes.
            configuration.timeoutIntervalForRequest = 600
            configuration.timeoutIntervalForResource = 600
            self.session = URLSession(configuration: configuration)
        }
    }

    public func checkHealth(config: BridgeConnectionConfig) async throws -> Data {
        guard let url = config.resolvedHealthURL else {
            throw DiscoveryError.invalidConfig("Could not determine /health URL from \(config.url).")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10
        request.setValue("Bearer \(config.token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw DiscoveryError.bridgeUnreachable("Non-HTTP response from \(url.absoluteString).")
        }
        guard http.statusCode == 200 else {
            let body = String(decoding: data, as: UTF8.self)
            throw DiscoveryError.bridgeUnreachable("HTTP \(http.statusCode): \(body)")
        }
        return data
    }

    public struct ForwardResponse: Sendable {
        public let statusCode: Int
        public let body: Data
    }

    public func postMCP(body: Data, config: BridgeConnectionConfig) async throws -> ForwardResponse {
        guard let url = config.resolvedMCPURL else {
            throw DiscoveryError.invalidConfig("Invalid MCP URL \(config.url).")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(config.token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = body

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw DiscoveryError.bridgeUnreachable("Non-HTTP response from \(url.absoluteString).")
        }
        return ForwardResponse(statusCode: http.statusCode, body: data)
    }
}

/// Forwards newline-delimited JSON-RPC 2.0 MCP messages between stdio and Syl's loopback HTTP server.
public actor SylStdioProxy {
    private let discovery: BridgeDiscovery
    private let options: BridgeDiscoveryOptions
    private let client: BridgeHTTPClient
    private let launchTimeoutSeconds: TimeInterval
    private var cachedConfig: BridgeConnectionConfig?

    public init(
        discovery: BridgeDiscovery = BridgeDiscovery(),
        options: BridgeDiscoveryOptions = BridgeDiscoveryOptions(),
        client: BridgeHTTPClient = BridgeHTTPClient(),
        launchTimeoutSeconds: TimeInterval = 10
    ) {
        self.discovery = discovery
        self.options = options
        self.client = client
        self.launchTimeoutSeconds = launchTimeoutSeconds
    }

    public func ensureConnected() async throws -> BridgeConnectionConfig {
        if let existing = try? discovery.loadConfig(options: options),
           (try? await client.checkHealth(config: existing)) != nil {
            cachedConfig = existing
            return existing
        }

        let hasEnvOverride = !(discovery.environment["SYL_MCP_URL"] ?? "").isEmpty
        if options.allowAutoLaunch && !hasEnvOverride && options.explicitConfigPath == nil {
            discovery.launchBridgeApp(useDevBridge: options.useDevBridge)
            let deadline = Date().addingTimeInterval(launchTimeoutSeconds)
            while Date() < deadline {
                if let loaded = try? discovery.loadConfig(options: options),
                   (try? await client.checkHealth(config: loaded)) != nil {
                    cachedConfig = loaded
                    return loaded
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }

        let config = try discovery.loadConfig(options: options)
        _ = try await client.checkHealth(config: config)
        cachedConfig = config
        return config
    }

    /// Answers each line as soon as Syl does, so a slow call doesn't hold up a ping or its own cancellation.
    public nonisolated func serve(_ lines: some Sequence<String>, write: @escaping @Sendable (Data) -> Void) async {
        await withDiscardingTaskGroup { group in
            for line in lines {
                group.addTask { await self.answer(line, write: write) }
            }
        }
    }

    /// `write` runs on the actor, so replies can't interleave.
    private func answer(_ line: String, write: (Data) -> Void) async {
        if let reply = await handleLine(line) { write(reply + Data("\n".utf8)) }
    }

    /// Processes one newline-delimited JSON-RPC request line.
    /// Returns `nil` when no response should be written to stdout (blank lines or JSON-RPC notifications).
    public func handleLine(_ line: String) async -> Data? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let requestData = Data(trimmed.utf8)

        let requestID = Self.extractRequestID(from: requestData)

        do {
            var config: BridgeConnectionConfig
            if let cachedConfig {
                config = cachedConfig
            } else {
                config = try await ensureConnected()
            }

            var response: BridgeHTTPClient.ForwardResponse
            do {
                response = try await post(requestData, config: config)
            } catch let error as URLError where error.code == .cannotConnectToHost {
                // Syl never received the request (e.g., it restarted on a new port): rediscover and retry once.
                config = try await ensureConnected()
                response = try await post(requestData, config: config)
            }

            // Token may have been rotated in Syl; reload connection.json and retry once.
            if response.statusCode == 401 {
                cachedConfig = nil
                config = try await ensureConnected()
                response = try await post(requestData, config: config)
            }

            if response.statusCode == 202 {
                return nil
            }
            if response.statusCode == 200 {
                return response.body.isEmpty ? nil : response.body
            }

            guard let requestID else { return nil }
            let detail = Self.extractErrorMessage(from: response.body) ?? "HTTP \(response.statusCode)"
            return Self.jsonRPCError(id: requestID, code: -32000, message: detail)
        } catch {
            guard let requestID else { return nil }
            return Self.jsonRPCError(id: requestID, code: -32001, message: error.localizedDescription)
        }
    }

    /// Once a request is sent, Syl may save its changes even if the reply is lost, so only a refused connection is safe to retry.
    private func post(_ body: Data, config: BridgeConnectionConfig) async throws -> BridgeHTTPClient.ForwardResponse {
        do {
            return try await client.postMCP(body: body, config: config)
        } catch let error as URLError {
            cachedConfig = nil
            guard error.code != .cannotConnectToHost else { throw error }
            throw DiscoveryError.responseLost(error.localizedDescription)
        }
    }

    private static func extractRequestID(from data: Data) -> Any? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object.keys.contains("id") else {
            return nil
        }
        return object["id"] ?? NSNull()
    }

    private static func extractErrorMessage(from data: Data) -> String? {
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let errorText = object["error"] as? String {
            return errorText
        }
        let raw = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? nil : raw
    }

    private static func jsonRPCError(id: Any, code: Int, message: String) -> Data {
        let payload: [String: Any] = [
            "jsonrpc": "2.0",
            "id": id,
            "error": [
                "code": code,
                "message": message
            ]
        ]
        return (try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])) ?? Data("{}".utf8)
    }
}
