import AppKit
import os
import SageKit
import SwiftData

/// Serves the ledger to agents on this Mac over authenticated loopback HTTP.
@MainActor @Observable
final class AgentServer {
    enum State: Equatable {
        case stopped, starting, running(port: UInt16), failed(String)
    }

    private struct Access {
        var token: String
        var isAllowed: Bool
    }

    private enum Keys {
        static let token = "agentAccessToken"
        static let isAllowed = "agentAccessAllowed"
        static let isReadOnly = "agentAccessReadOnly"
    }

    #if DEBUG
    private static let preferredPort: UInt16 = 48174
    private static let environmentName = "local-development"
    #else
    private static let preferredPort = SylMCPHTTPServer.defaultPort
    private static let environmentName = CloudKitEnvironment.current == .development ? "cloud-development" : "production"
    #endif

    private(set) var state: State = .stopped
    private(set) var activity: [SylMCPActivityEvent] = []
    private(set) var token: String

    var isAllowed: Bool {
        didSet {
            defaults.set(isAllowed, forKey: Keys.isAllowed)
            access.withLock { [isAllowed] in $0.isAllowed = isAllowed }
        }
    }

    var isReadOnly: Bool {
        didSet { defaults.set(isReadOnly, forKey: Keys.isReadOnly) }
    }

    let connectionFile = AgentConnectionFile()
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let access: OSAllocatedUnfairLock<Access>
    @ObservationIgnored private var server: SylMCPHTTPServer?
    @ObservationIgnored private var terminationObserver: (any NSObjectProtocol)?

    init(defaults: UserDefaults = SagePreferences.defaults) {
        self.defaults = defaults
        let savedToken = defaults.string(forKey: Keys.token) ?? SylMCPAuth.generateToken()
        let allowed = defaults.bool(forKey: Keys.isAllowed)
        defaults.set(savedToken, forKey: Keys.token)
        token = savedToken
        isAllowed = allowed
        isReadOnly = defaults.bool(forKey: Keys.isReadOnly)
        access = OSAllocatedUnfairLock(initialState: Access(token: savedToken, isAllowed: allowed))
    }

    func start(container: ModelContainer, cloudSync: CloudSyncMonitor) async {
        guard server == nil else { return }
        state = .starting
        let server = SylMCPHTTPServer(
            handler: makeHandler(container: container),
            tokenProvider: { [access] in access.withLock { $0.token } },
            isPausedProvider: { [access] in access.withLock { !$0.isAllowed } },
            healthProvider: { [weak self] in
                SylMCPHealthSnapshot(
                    readOnly: self?.isReadOnly ?? true,
                    paused: self?.isAllowed == false,
                    cloudSyncStatus: cloudSync.summary,
                    currencyCode: try? Self.currencyCode()
                )
            }
        )
        self.server = server

        do {
            let port: UInt16
            do {
                port = try await server.start(port: Self.preferredPort)
            } catch {
                port = try await server.start(port: 0)
            }
            try writeConnectionFile(port: port)
            state = .running(port: port)
            terminationObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.willTerminateNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.stop() }
            }
        } catch {
            stop()
            state = .failed(error.localizedDescription)
        }
    }

    func stop() {
        server?.stop()
        server = nil
        connectionFile.removeIfOwned()
        terminationObserver.map(NotificationCenter.default.removeObserver)
        terminationObserver = nil
        state = .stopped
    }

    func replaceToken() {
        let newToken = SylMCPAuth.generateToken()
        defaults.set(newToken, forKey: Keys.token)
        token = newToken
        access.withLock { $0.token = newToken }
        guard case .running(let port) = state else { return }
        do {
            try writeConnectionFile(port: port)
        } catch {
            stop()
            state = .failed(error.localizedDescription)
        }
    }

    func clearActivity() {
        activity.removeAll()
    }

    private func makeHandler(container: ModelContainer) -> SylMCPHandler {
        SylMCPHandler(
            expenseStore: ExpenseStore(modelContainer: container),
            configuration: SylMCPConfiguration(
                serverName: "syl",
                serverVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
                isAllowed: { [weak self] in self?.isAllowed ?? false },
                isReadOnly: { [weak self] in self?.isReadOnly ?? true },
                currencyCodeProvider: { try Self.currencyCode() },
                smartTaggingModeProvider: { SmartTaggingMode.stored(in: SagePreferences.defaults) ?? .history },
                onActivity: { [weak self] event in self?.record(event) }
            )
        )
    }

    /// Setup chooses the currency, so agents can't add amounts before it finishes.
    private static func currencyCode() throws -> String {
        guard UserDefaults.standard.bool(forKey: "hasOpenedAppOnce"),
              let code = LedgerCurrency.persistedCode(defaults: SagePreferences.defaults) else {
            throw LedgerCurrency.Error.notEstablished
        }
        return code
    }

    private func record(_ event: SylMCPActivityEvent) {
        activity.insert(event, at: 0)
        if activity.count > 100 { activity.removeLast() }
    }

    private func writeConnectionFile(port: UInt16) throws {
        try connectionFile.write(AgentConnectionFile.Contents(
            bundleIdentifier: Bundle.main.bundleIdentifier,
            environment: Self.environmentName,
            url: "http://127.0.0.1:\(port)/mcp",
            healthURL: "http://127.0.0.1:\(port)/health",
            port: port,
            token: token,
            pid: ProcessInfo.processInfo.processIdentifier,
            updatedAt: .now
        ))
    }
}
