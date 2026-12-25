import Foundation
import Network
import Testing
@testable import SylMCPProxyCore

@Suite("SylMCPProxy")
struct SylMCPProxyTests {
    @Test
    func parsesCLIOptionsAndEnvironmentOverrides() throws {
        let devOpts = try BridgeDiscoveryOptions.parse(arguments: ["--dev", "--no-launch", "--check"])
        #expect(devOpts.useDevBridge)
        #expect(!devOpts.allowAutoLaunch)
        #expect(devOpts.checkOnly)

        let discovery = BridgeDiscovery(
            homeDirectory: URL(fileURLWithPath: "/Users/example"),
            environment: [
                "SYL_MCP_URL": "http://127.0.0.1:49999/mcp",
                "SYL_MCP_TOKEN": "secret-token"
            ]
        )
        let config = try discovery.loadConfig(options: BridgeDiscoveryOptions())
        #expect(config.url == "http://127.0.0.1:49999/mcp")
        #expect(config.token == "secret-token")
        #expect(config.resolvedHealthURL?.absoluteString == "http://127.0.0.1:49999/health")
    }

    @Test
    func findsTheConnectionFileAndTheInstalledApp() {
        let discovery = BridgeDiscovery(homeDirectory: URL(fileURLWithPath: "/Users/example"), environment: [:])
        #expect(
            discovery.defaultConfigURL(useDevBridge: false).path
                == "/Users/example/.syl-bridge/connection.json"
        )
        #expect(
            discovery.defaultConfigURL(useDevBridge: true).path
                == "/Users/example/.syl-bridge/connection-dev.json"
        )
        #expect(discovery.launchArguments(useDevBridge: false) { $0.path == "/Users/example/Applications/Syl.app" }
            == ["-g", "/Users/example/Applications/Syl.app"])
        let bundled = BridgeDiscovery(
            homeDirectory: URL(fileURLWithPath: "/Users/example"),
            environment: [:],
            executableURL: URL(fileURLWithPath: "/Volumes/Apps/Syl.app/Contents/Helpers/syl-mcp")
        )
        #expect(bundled.launchArguments(useDevBridge: false) { _ in true } == ["-g", "/Volumes/Apps/Syl.app"])
        #expect(discovery.launchArguments(useDevBridge: false) { _ in false } == ["-g", "-b", "me.enzottic.FinanceTracker"])
        #expect(discovery.launchArguments(useDevBridge: true) { _ in false } == ["-g", "-b", "me.enzottic.FinanceTracker-debug"])
    }

    @Test
    func forwardsJSONRPCNotificationsPausedErrorsAndTokenRotationOverLoopback() async throws {
        let mock = MockLoopbackServer(initialToken: "token-v1")
        let port = try await mock.start()
        defer { mock.stop() }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SylMCPProxyTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let configURL = tempDir.appendingPathComponent("connection.json")
        func writeConfig(token: String) throws {
            let info = BridgeConnectionConfig(
                url: "http://127.0.0.1:\(port)/mcp",
                healthURL: "http://127.0.0.1:\(port)/health",
                port: port,
                token: token
            )
            let data = try JSONEncoder().encode(info)
            try data.write(to: configURL, options: .atomic)
        }
        try writeConfig(token: "token-v1")

        let proxy = SylStdioProxy(
            discovery: BridgeDiscovery(environment: [:]),
            options: BridgeDiscoveryOptions(explicitConfigPath: configURL.path, allowAutoLaunch: false)
        )

        // 1. Standard JSON-RPC request -> 200 OK JSON response
        let pingReply = try #require(await proxy.handleLine(#"{"jsonrpc":"2.0","id":1,"method":"ping"}"#))
        let pingJSON = try #require(try JSONSerialization.jsonObject(with: pingReply) as? [String: Any])
        #expect(pingJSON["id"] as? Int == 1)

        // 2. Notification -> 202 Accepted -> nil stdout output
        let notifReply = await proxy.handleLine(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#)
        #expect(notifReply == nil)

        // 3. Token rotation in connection.json -> transparent 401 reload + retry
        mock.setToken("token-v2")
        try writeConfig(token: "token-v2")
        let rotatedReply = try #require(await proxy.handleLine(#"{"jsonrpc":"2.0","id":2,"method":"ping"}"#))
        let rotatedJSON = try #require(try JSONSerialization.jsonObject(with: rotatedReply) as? [String: Any])
        #expect(rotatedJSON["id"] as? Int == 2)
        #expect(rotatedJSON["error"] == nil)

        // 4. Bridge paused (503) -> clean JSON-RPC error preserving request ID
        mock.setPaused(true)
        let pausedReply = try #require(await proxy.handleLine(#"{"jsonrpc":"2.0","id":3,"method":"tools/list"}"#))
        let pausedJSON = try #require(try JSONSerialization.jsonObject(with: pausedReply) as? [String: Any])
        #expect(pausedJSON["id"] as? Int == 3)
        let errorObj = try #require(pausedJSON["error"] as? [String: Any])
        #expect((errorObj["message"] as? String)?.contains("turned off") == true)
    }

    @Test
    func neverResendsARequestSylMayHaveHandled() async throws {
        let mock = MockLoopbackServer(initialToken: "token")
        mock.dropsRequests = true
        let port = try await mock.start()
        defer { mock.stop() }

        let proxy = SylStdioProxy(
            discovery: BridgeDiscovery(environment: [
                "SYL_MCP_URL": "http://127.0.0.1:\(port)/mcp", "SYL_MCP_TOKEN": "token"
            ]),
            options: BridgeDiscoveryOptions(allowAutoLaunch: false)
        )
        let reply = try #require(await proxy.handleLine(#"{"jsonrpc":"2.0","id":1,"method":"tools/call"}"#))
        let json = try #require(try JSONSerialization.jsonObject(with: reply) as? [String: Any])
        let error = try #require(json["error"] as? [String: Any])
        #expect((error["message"] as? String)?.contains("may already be saved") == true)
        #expect(mock.requestCount == 1)
    }

    @Test
    func aSlowCallDoesNotHoldUpLaterMessages() async throws {
        let mock = MockLoopbackServer(initialToken: "token")
        let port = try await mock.start()
        defer { mock.stop() }
        let proxy = SylStdioProxy(
            discovery: BridgeDiscovery(environment: [
                "SYL_MCP_URL": "http://127.0.0.1:\(port)/mcp", "SYL_MCP_TOKEN": "token"
            ]),
            options: BridgeDiscoveryOptions(allowAutoLaunch: false)
        )
        let (replies, continuation) = AsyncStream.makeStream(of: Data.self)
        await proxy.serve([#"{"jsonrpc":"2.0","id":1,"method":"slow"}"#, #"{"jsonrpc":"2.0","id":2,"method":"ping"}"#]) {
            continuation.yield($0)
        }
        continuation.finish()
        var ids: [Int?] = []
        for await reply in replies {
            #expect(reply.last == UInt8(ascii: "\n"))
            ids.append((try JSONSerialization.jsonObject(with: reply) as? [String: Any])?["id"] as? Int)
        }
        #expect(ids == [2, 1])
    }

    @Test
    func retriesWhenSylRestartedOnAnotherPort() async throws {
        let configURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: configURL) }
        func start() async throws -> MockLoopbackServer {
            let mock = MockLoopbackServer(initialToken: "token")
            let port = try await mock.start()
            let config = BridgeConnectionConfig(url: "http://127.0.0.1:\(port)/mcp", port: port, token: "token")
            try JSONEncoder().encode(config).write(to: configURL, options: .atomic)
            return mock
        }
        let proxy = SylStdioProxy(
            discovery: BridgeDiscovery(environment: [:]),
            options: BridgeDiscoveryOptions(explicitConfigPath: configURL.path, allowAutoLaunch: false)
        )
        let first = try await start()
        _ = await proxy.handleLine(#"{"jsonrpc":"2.0","id":1,"method":"ping"}"#)
        first.stop()
        try await Task.sleep(for: .milliseconds(100))

        let second = try await start()
        defer { second.stop() }
        let reply = try #require(await proxy.handleLine(#"{"jsonrpc":"2.0","id":2,"method":"ping"}"#))
        let json = try #require(try JSONSerialization.jsonObject(with: reply) as? [String: Any])
        #expect(json["error"] == nil)
        #expect(second.requestCount == 1)
    }
}

private final class MockLoopbackServer: @unchecked Sendable {
    /// Closes the connection without answering, as if Syl quit or timed out partway through.
    var dropsRequests = false
    private(set) var requestCount = 0
    private let queue = DispatchQueue(label: "MockLoopbackServer")
    private let lock = NSLock()
    private var token: String
    private var paused = false
    private var listener: NWListener?

    init(initialToken: String) {
        self.token = initialToken
    }

    func setToken(_ newToken: String) {
        lock.withLock { token = newToken }
    }

    func setPaused(_ value: Bool) {
        lock.withLock { paused = value }
    }

    func start() async throws -> UInt16 {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        let listener = try NWListener(using: params)
        self.listener = listener

        return try await withCheckedThrowingContinuation { continuation in
            let resumed = LockedFlag()
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if resumed.mark(), let port = listener.port?.rawValue {
                        continuation.resume(returning: port)
                    }
                case .failed(let error):
                    if resumed.mark() {
                        continuation.resume(throwing: error)
                    }
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] conn in
                self?.serve(conn)
            }
            listener.start(queue: queue)
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func serve(_ conn: NWConnection) {
        conn.start(queue: queue)
        receive(conn, buffer: Data())
    }

    private func receive(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, _, error in
            guard let self, error == nil else { conn.cancel(); return }
            var acc = buffer
            if let data { acc.append(data) }
            guard let sep = acc.range(of: Data("\r\n\r\n".utf8)) else {
                self.receive(conn, buffer: acc)
                return
            }
            let head = String(decoding: acc[..<sep.lowerBound], as: UTF8.self)
            let lines = head.components(separatedBy: "\r\n")
            let parts = (lines.first ?? "").split(separator: " ")
            let path = parts.count >= 2 ? String(parts[1]) : "/"
            var headers: [String: String] = [:]
            for line in lines.dropFirst() {
                if let colon = line.firstIndex(of: ":") {
                    headers[line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()] =
                        line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                }
            }
            let contentLength = Int(headers["content-length"] ?? "0") ?? 0
            let bodyStart = sep.upperBound
            guard acc.count - bodyStart >= contentLength else {
                self.receive(conn, buffer: acc)
                return
            }
            let body = acc.subdata(in: bodyStart..<(bodyStart + contentLength))

            let (expectedToken, isPaused) = self.lock.withLock { (self.token, self.paused) }
            let auth = headers["authorization"]
            guard auth == "Bearer \(expectedToken)" else {
                self.write(conn, status: "401 Unauthorized", body: Data("{\"error\":\"Unauthorized\"}".utf8))
                return
            }
            if path == "/health" {
                self.write(conn, status: "200 OK", body: Data("{\"status\":\"ok\"}".utf8))
                return
            }
            self.requestCount += 1
            if self.dropsRequests {
                conn.cancel()
                return
            }
            if isPaused {
                self.write(conn, status: "503 Service Unavailable", body: Data("{\"error\":\"Agent access is turned off.\"}".utf8))
                return
            }
            if let obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any], !obj.keys.contains("id") {
                self.write(conn, status: "202 Accepted", body: Data())
                return
            }
            let obj = (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:]
            let reply: [String: Any] = ["jsonrpc": "2.0", "id": obj["id"] ?? NSNull(), "result": [:]]
            let replyData = (try? JSONSerialization.data(withJSONObject: reply)) ?? Data("{}".utf8)
            self.queue.asyncAfter(deadline: .now() + (obj["method"] as? String == "slow" ? 0.5 : 0)) {
                self.write(conn, status: "200 OK", body: replyData)
            }
        }
    }

    private func write(_ conn: NWConnection, status: String, body: Data) {
        let header = "HTTP/1.1 \(status)\r\nContent-Length: \(body.count)\r\nContent-Type: application/json\r\nConnection: close\r\n\r\n"
        var wire = Data(header.utf8)
        wire.append(body)
        conn.send(content: wire, completion: .contentProcessed { _ in conn.cancel() })
    }
}

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    func mark() -> Bool {
        lock.withLock {
            if done { return false }
            done = true
            return true
        }
    }
}
