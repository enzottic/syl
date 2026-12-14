import SageKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

nonisolated struct ExpenseDocument: FileDocument {
    enum Format { case backup, csv }

    static let readableContentTypes: [UTType] = [.json, .commaSeparatedText]
    let filename = "syl-expenses-\(UUID().uuidString.lowercased())"
    let contentType: UTType
    let data: Data

    @MainActor
    init(_ format: Format, modelContainer: ModelContainer, currencyCode: String) async throws {
        switch format {
        case .backup:
            contentType = .json
            let snapshot = try ExpenseBackupCodec.snapshot(modelContainer: modelContainer, currency: currencyCode)
            data = try await Task.detached(priority: .userInitiated) {
                try ExpenseBackupCodec.encode(snapshot)
            }.value
        case .csv:
            contentType = .commaSeparatedText
            let reader = ModelContext(modelContainer)
            let rows = try reader.fetch(FetchDescriptor<Expense>()).toExportable()
            data = try await Task.detached(priority: .userInitiated) {
                Data(try ExpenseCSVCodec.encode(rows, currencyCode: currencyCode).utf8)
            }.value
        }
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
        contentType = configuration.contentType
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }

    @concurrent
    static func read(from url: URL) async throws -> ExpenseImportSource {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8) else {
            throw ExpenseBackupError.invalid("the file is not UTF-8 text.")
        }

        // A malformed JSON document must never be retried as a legacy CSV.
        let first = text.first { !$0.isWhitespace && $0 != "\u{FEFF}" }
        if url.pathExtension.lowercased() == "json" || first == "{" || first == "[" {
            let json = text.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{FEFF}")))
            return .backup(try ExpenseBackupCodec.decode(Data(json.utf8)))
        }
        return .csv(try ExpenseCSVCodec.decode(text))
    }
}
