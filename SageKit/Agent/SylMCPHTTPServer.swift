//
//  SylMCPHTTPServer.swift
//  SageKit
//

import Foundation
import Network
import Security

/// Cryptographic helpers for authenticating local loopback MCP requests.
public enum SylMCPAuth {
    /// Generates a 256-bit cryptographically random URL-safe bearer token.
    public static nonisolated func generateToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        if status != errSecSuccess {
            for index in bytes.indices {
                bytes[index] = UInt8.random(in: .min ... .max)
            }
        }
        return Data(bytes)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static nonisolated func constantTimeEquals(_ lhs: String, _ rhs: String) -> Bool {
        let a = Array(lhs.utf8)
        let b = Array(rhs.utf8)
        let maxLen = max(a.count, b.count)
        var diff: UInt8 = a.count == b.count ? 0 : 1
        for index in 0..<maxLen {
            let lhsByte = index < a.count ? a[index] : 0
            let rhsByte = index < b.count ? b[index] : 0
            diff |= lhsByte ^ rhsByte
        }
        return diff == 0
    }
}

public struct SylMCPHealthSnapshot: Codable, Equatable, Sendable {
    public let status: String
    public let service: String
    public let readOnly: Bool
    public let paused: Bool
    public let cloudSyncStatus: String
    public let currencyCode: String?

    public init(
        status: String = "ok",
        service: String = "syl",
        readOnly: Bool,
        paused: Bool,
        cloudSyncStatus: String,
        currencyCode: String?
    ) {
        self.status = status
        self.service = service
        self.readOnly = readOnly
        self.paused = paused
        self.cloudSyncStatus = cloudSyncStatus
        self.currencyCode = currencyCode
    }
}

/// Loopback-only HTTP server implementing MCP Streamable HTTP (`POST /mcp`) and authenticated `GET /health`.
/// Hardened against remote exposure, unauthorized local processes, and browser DNS rebinding.
public final class SylMCPHTTPServer: @unchecked Sendable {
    public static let defaultPort: UInt16 = 48173
    private static let maximumBodyBytes = 2 * 1024 * 1024
    private static let maximumHeaderBytes = 32 * 1024

    public enum ServerError: LocalizedError {
        case invalidPort(UInt16)
        case listenerFailed(String)

        public var errorDescription: String? {
            switch self {
            case .invalidPort(let port):
                return "Invalid TCP port \(port)."
            case .listenerFailed(let reason):
                return "Could not start local MCP server: \(reason)"
            }
        }
    }

    private let handler: SylMCPHandler
    private let tokenProvider: @Sendable () -> String
    private let isPausedProvider: @Sendable () -> Bool
    private let healthProvider: @Sendable @MainActor () -> SylMCPHealthSnapshot
    private let readTimeout: TimeInterval
    private let queue = DispatchQueue(label: "me.enzottic.SylMCPHTTPServer")

    private var listener: NWListener?
    private var activePort: UInt16 = 0
    private var startContinuation: CheckedContinuation<UInt16, any Error>?

    public var boundPort: UInt16? {
        queue.sync { activePort == 0 ? nil : activePort }
    }

    public init(
        handler: SylMCPHandler,
        tokenProvider: @escaping @Sendable () -> String,
        isPausedProvider: @escaping @Sendable () -> Bool = { false },
        readTimeout: TimeInterval = 10,
        healthProvider: @escaping @Sendable @MainActor () -> SylMCPHealthSnapshot
    ) {
        self.handler = handler
        self.tokenProvider = tokenProvider
        self.isPausedProvider = isPausedProvider
        self.readTimeout = readTimeout
        self.healthProvider = healthProvider
    }

    deinit {
        // The last reference can be released on `queue`, where `stop()` would deadlock.
        listener?.cancel()
    }

    /// Starts listening strictly on `127.0.0.1` and returns the bound port (useful when passing `port: 0`).
    @discardableResult
    public func start(port: UInt16 = defaultPort) async throws -> UInt16 {
        stop()

        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        if port > 0 {
            guard let nwPort = NWEndpoint.Port(rawValue: port) else {
                throw ServerError.invalidPort(port)
            }
            parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: nwPort)
        } else {
            parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        }

        let listener: NWListener
        do {
            listener = try NWListener(using: parameters)
        } catch {
            throw ServerError.listenerFailed(error.localizedDescription)
        }

        return try await withCheckedThrowingContinuation { continuation in
            queue.async { [weak self, listener] in
                guard let self else {
                    continuation.resume(throwing: ServerError.listenerFailed("Server was deallocated."))
                    return
                }
                self.listener = listener
                self.startContinuation = continuation

                listener.stateUpdateHandler = { [weak self, weak listener] state in
                    // A replaced listener reports its cancellation after the next one has started.
                    guard let self, let listener, self.listener === listener else { return }
                    switch state {
                    case .ready:
                        let resolvedPort = listener.port?.rawValue ?? port
                        self.activePort = resolvedPort
                        if let pending = self.startContinuation {
                            self.startContinuation = nil
                            pending.resume(returning: resolvedPort)
                        }
                    case .failed(let error):
                        if let pending = self.startContinuation {
                            self.startContinuation = nil
                            pending.resume(throwing: ServerError.listenerFailed(error.localizedDescription))
                        }
                        self.activePort = 0
                    case .cancelled:
                        if let pending = self.startContinuation {
                            self.startContinuation = nil
                            pending.resume(throwing: ServerError.listenerFailed("Listener cancelled."))
                        }
                        self.activePort = 0
                    default:
                        break
                    }
                }

                listener.newConnectionHandler = { [weak self] connection in
                    self?.handleConnection(connection)
                }

                listener.start(queue: self.queue)
            }
        }
    }

    public func stop() {
        queue.sync {
            listener?.cancel()
            listener = nil
            activePort = 0
            if let pending = startContinuation {
                startContinuation = nil
                pending.resume(throwing: ServerError.listenerFailed("Server stopped."))
            }
        }
    }

    // MARK: - Connection Handling

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        // Covers receiving the request, not handling it: tagging a large batch can take minutes.
        let timeout = DispatchWorkItem { connection.cancel() }
        queue.asyncAfter(deadline: .now() + readTimeout, execute: timeout)
        readLoop(connection: connection, buffer: Data(), timeout: timeout)
    }

    private func readLoop(connection: NWConnection, buffer: Data, timeout: DispatchWorkItem) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            if error != nil {
                connection.cancel()
                return
            }

            var accumulated = buffer
            if let data, !data.isEmpty {
                accumulated.append(data)
            }

            switch Self.parseHTTPRequest(from: accumulated) {
            case .incomplete:
                if isComplete || accumulated.count > Self.maximumHeaderBytes + Self.maximumBodyBytes {
                    self.send(response: HTTPResponse(status: 400, reason: "Bad Request", body: Data("{\"error\":\"Malformed HTTP request\"}".utf8)), on: connection)
                    return
                }
                self.readLoop(connection: connection, buffer: accumulated, timeout: timeout)

            case .tooLarge:
                self.send(response: HTTPResponse(status: 413, reason: "Payload Too Large", body: Data("{\"error\":\"Request exceeds 2 MB limit\"}".utf8)), on: connection)

            case .malformed(let message):
                let body = Data("{\"error\":\"\(Self.escapeJSON(message))\"}".utf8)
                self.send(response: HTTPResponse(status: 400, reason: "Bad Request", body: body), on: connection)

            case .complete(let request):
                timeout.cancel()
                let portSnapshot = self.activePort
                Task { [weak self] in
                    guard let self else {
                        connection.cancel()
                        return
                    }
                    let response = await self.route(request: request, boundPort: portSnapshot)
                    self.queue.async {
                        self.send(response: response, on: connection)
                    }
                }
            }
        }
    }

    private func send(response: HTTPResponse, on connection: NWConnection) {
        let wireData = response.serialized()
        connection.send(content: wireData, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    // MARK: - Routing & Security Validation

    private func route(request: HTTPRequest, boundPort: UInt16) async -> HTTPResponse {
        // Reject browser cross-origin calls unconditionally.
        if request.headers["origin"] != nil {
            return HTTPResponse(
                status: 403,
                reason: "Forbidden",
                body: Data("{\"error\":\"Browser origins are not permitted.\"}".utf8)
            )
        }

        // DNS rebinding guard: Host header must explicitly target loopback.
        if let host = request.headers["host"], !Self.isAllowedLoopbackHost(host, port: boundPort) {
            return HTTPResponse(
                status: 403,
                reason: "Forbidden",
                body: Data("{\"error\":\"Invalid Host header.\"}".utf8)
            )
        }

        // Require constant-time Bearer token authentication on every endpoint.
        let expectedToken = tokenProvider()
        guard let authorization = request.headers["authorization"],
              let providedToken = Self.extractBearerToken(from: authorization),
              !expectedToken.isEmpty,
              SylMCPAuth.constantTimeEquals(providedToken, expectedToken) else {
            return HTTPResponse(
                status: 401,
                reason: "Unauthorized",
                headers: ["WWW-Authenticate": "Bearer realm=\"syl\""],
                body: Data("{\"error\":\"Missing or invalid bearer token.\"}".utf8)
            )
        }

        let path = request.path.split(separator: "?", maxSplits: 1).first.map(String.init) ?? request.path

        if path == "/health" {
            guard request.method == "GET" else {
                return HTTPResponse(status: 405, reason: "Method Not Allowed", headers: ["Allow": "GET"], body: Data())
            }
            let snapshot = await MainActor.run { healthProvider() }
            let data = (try? JSONEncoder().encode(snapshot)) ?? Data("{}".utf8)
            return HTTPResponse(status: 200, reason: "OK", body: data)
        }

        if path == "/mcp" {
            if isPausedProvider() {
                return HTTPResponse(
                    status: 503,
                    reason: "Service Unavailable",
                    body: Data("{\"error\":\"Agent access is turned off. Turn it on under Agents in Syl's settings on this Mac.\"}".utf8)
                )
            }

            switch request.method {
            case "POST":
                let mcpResponse = await handler.handle(requestData: request.body)
                switch mcpResponse {
                case .json(let data):
                    return HTTPResponse(status: 200, reason: "OK", body: data)
                case .accepted:
                    return HTTPResponse(status: 202, reason: "Accepted", body: Data())
                }
            case "DELETE":
                return HTTPResponse(status: 200, reason: "OK", body: Data())
            default:
                return HTTPResponse(
                    status: 405,
                    reason: "Method Not Allowed",
                    headers: ["Allow": "POST, DELETE"],
                    body: Data("{\"error\":\"Use POST /mcp for JSON-RPC requests.\"}".utf8)
                )
            }
        }

        return HTTPResponse(
            status: 404,
            reason: "Not Found",
            body: Data("{\"error\":\"Not found. Use POST /mcp or GET /health.\"}".utf8)
        )
    }

    // MARK: - HTTP Parsing

    struct HTTPRequest {
        let method: String
        let path: String
        let headers: [String: String]
        let body: Data
    }

    struct HTTPResponse {
        let status: Int
        let reason: String
        var headers: [String: String] = [:]
        let body: Data

        func serialized() -> Data {
            var lines = [
                "HTTP/1.1 \(status) \(reason)",
                "Content-Length: \(body.count)",
                "Connection: close",
                "Cache-Control: no-store"
            ]
            if !body.isEmpty {
                lines.append("Content-Type: application/json; charset=utf-8")
            }
            for (key, value) in headers.sorted(by: { $0.key < $1.key }) {
                lines.append("\(key): \(value)")
            }
            let head = lines.joined(separator: "\r\n") + "\r\n\r\n"
            var data = Data(head.utf8)
            data.append(body)
            return data
        }
    }

    private enum ParseResult {
        case incomplete
        case tooLarge
        case malformed(String)
        case complete(HTTPRequest)
    }

    private static let headerTerminator = Data([0x0D, 0x0A, 0x0D, 0x0A])

    private static func parseHTTPRequest(from data: Data) -> ParseResult {
        guard let separatorRange = data.range(of: headerTerminator) else {
            return data.count > maximumHeaderBytes ? .tooLarge : .incomplete
        }

        let headerData = data[..<separatorRange.lowerBound]
        guard let headerText = String(data: headerData, encoding: .utf8) else {
            return .malformed("Headers are not valid UTF-8.")
        }

        let lines = headerText.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            return .malformed("Empty request line.")
        }

        let requestParts = requestLine.split(separator: " ")
        guard requestParts.count >= 2 else {
            return .malformed("Invalid HTTP request line.")
        }

        let method = String(requestParts[0]).uppercased()
        let path = String(requestParts[1])

        var headers: [String: String] = [:]
        for line in lines.dropFirst() where !line.isEmpty {
            guard let colon = line.firstIndex(of: ":") else {
                return .malformed("Malformed HTTP header.")
            }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[key] = value
        }

        if let transferEncoding = headers["transfer-encoding"],
           transferEncoding.lowercased().contains("chunked") {
            return .malformed("Chunked transfer encoding is not supported; send Content-Length.")
        }

        let contentLength: Int
        if let lengthHeader = headers["content-length"] {
            guard let parsed = Int(lengthHeader), parsed >= 0 else {
                return .malformed("Invalid Content-Length header.")
            }
            guard parsed <= maximumBodyBytes else { return .tooLarge }
            contentLength = parsed
        } else {
            contentLength = 0
        }

        let bodyStart = separatorRange.upperBound
        let availableBodyBytes = data.count - bodyStart
        guard availableBodyBytes >= contentLength else {
            return .incomplete
        }

        let body = data.subdata(in: bodyStart..<(bodyStart + contentLength))
        return .complete(HTTPRequest(method: method, path: path, headers: headers, body: body))
    }

    private static func isAllowedLoopbackHost(_ hostHeader: String, port: UInt16) -> Bool {
        let normalized = hostHeader.trimmingCharacters(in: .whitespaces).lowercased()
        var allowed: Set<String> = ["127.0.0.1", "localhost", "[::1]"]
        if port > 0 {
            allowed.insert("127.0.0.1:\(port)")
            allowed.insert("localhost:\(port)")
            allowed.insert("[::1]:\(port)")
        }
        return allowed.contains(normalized)
    }

    private static func extractBearerToken(from header: String) -> String? {
        let parts = header.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard parts.count == 2, parts[0].caseInsensitiveCompare("Bearer") == .orderedSame else { return nil }
        return String(parts[1]).trimmingCharacters(in: .whitespaces)
    }

    private static func escapeJSON(_ string: String) -> String {
        string
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
