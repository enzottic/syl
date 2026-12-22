import Darwin
import Foundation

/// Tells `syl-mcp` where the running app listens and how to authenticate.
struct AgentConnectionFile {
    struct Contents: Codable {
        var version = 1
        let bundleIdentifier: String?
        let environment: String
        let url: String
        let healthURL: String
        let port: UInt16
        let token: String
        let pid: Int32
        let updatedAt: Date
    }

    #if DEBUG
    private static let filename = "connection-dev.json"
    #else
    private static let filename = "connection.json"
    #endif

    private let url: URL
    private let legacyURL: URL

    /// The sandbox grants these folders outside the container, so agents can read them without Full Disk Access.
    /// It can't create a missing parent, so the main folder sits directly in the home folder.
    init(home: URL = Self.userHome) {
        url = home.appending(path: ".syl-bridge", directoryHint: .isDirectory).appending(path: Self.filename)
        legacyURL = home.appending(path: ".config/syl-bridge", directoryHint: .isDirectory).appending(path: Self.filename)
    }

    private static var userHome: URL {
        let home = getpwuid(getuid())?.pointee.pw_dir.map { String(cString: $0) } ?? NSHomeDirectory()
        return URL(filePath: home, directoryHint: .isDirectory)
    }

    func write(_ contents: Contents) throws {
        try write(contents, to: url)
        // Copies of syl-mcp installed for Syl Bridge still look here.
        if FileManager.default.fileExists(atPath: legacyURL.deletingLastPathComponent().path) {
            try? write(contents, to: legacyURL)
        }
    }

    private func write(_ contents: Contents, to url: URL) throws {
        let files = FileManager.default
        let folder = url.deletingLastPathComponent()
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(contents).write(to: url, options: .atomic)
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    /// Leaves the file alone when another copy of Syl has replaced it.
    func removeIfOwned() {
        removeIfOwned(url)
        removeIfOwned(legacyURL)
    }

    private func removeIfOwned(_ url: URL) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: url),
              let contents = try? decoder.decode(Contents.self, from: data),
              contents.pid == ProcessInfo.processInfo.processIdentifier else { return }
        try? FileManager.default.removeItem(at: url)
    }
}
