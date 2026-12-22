import Foundation
import Testing

@MainActor
struct AgentAccessTests {
    private let contents = AgentConnectionFile.Contents(
        bundleIdentifier: nil, environment: "test", url: "http://127.0.0.1:1/mcp", healthURL: "http://127.0.0.1:1/health",
        port: 1, token: "token", pid: ProcessInfo.processInfo.processIdentifier, updatedAt: .now
    )

    @Test func accessIsOffUntilTheUserTurnsItOn() throws {
        let suite = "AgentAccessTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let server = AgentServer(defaults: defaults)
        #expect(!server.isAllowed)
        server.isAllowed = true
        #expect(AgentServer(defaults: defaults).isAllowed)
    }

    @Test(arguments: [false, true])
    func connectionFileAlsoUpdatesAnExistingSylBridgeFolder(hasSylBridge: Bool) throws {
        let home = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let legacy = home.appending(path: ".config/syl-bridge", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: hasSylBridge ? legacy : home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        func names(_ folder: URL) -> [String]? { try? FileManager.default.contentsOfDirectory(atPath: folder.path) }

        let file = AgentConnectionFile(home: home)
        try file.write(contents)
        #expect(names(home.appending(path: ".syl-bridge"))?.count == 1)
        #expect(names(legacy)?.count == (hasSylBridge ? 1 : nil))

        file.removeIfOwned()
        #expect(names(home.appending(path: ".syl-bridge")) == [])
        #expect(names(legacy) == (hasSylBridge ? [] : nil))
    }
}
