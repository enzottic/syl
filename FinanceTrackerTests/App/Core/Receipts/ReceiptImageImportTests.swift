import Foundation
import Testing
import UIKit
@testable import SageKit

@Suite("Receipt image import")
struct ReceiptImageImportTests {
    @Test
    func loadsValidImagesAndRemovesOnlyInboxCopiesEvenOnFailure() throws {
        let imageData = try #require(
            UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in }.pngData()
        )
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let inbox = root.appendingPathComponent("Inbox")
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let inboxCopy = inbox.appendingPathComponent("receipt.png")
        let original = root.appendingPathComponent("receipt.png")
        let invalidCopy = inbox.appendingPathComponent("broken.png")
        try imageData.write(to: inboxCopy)
        try imageData.write(to: original)
        try Data("not an image".utf8).write(to: invalidCopy)

        #expect(try ReceiptImageImport.loadData(from: inboxCopy, inboxDirectory: inbox) == imageData)
        #expect(try ReceiptImageImport.loadData(from: original, inboxDirectory: inbox) == imageData)
        #expect(throws: ReceiptImageImport.Error.invalidImage) {
            try ReceiptImageImport.loadData(from: invalidCopy, inboxDirectory: inbox)
        }

        #expect(!FileManager.default.fileExists(atPath: inboxCopy.path))
        #expect(!FileManager.default.fileExists(atPath: invalidCopy.path))
        #expect(FileManager.default.fileExists(atPath: original.path))
    }

    @Test
    func rejectsNonFileURL() {
        #expect(throws: ReceiptImageImport.Error.unsupportedURL) {
            try ReceiptImageImport.loadData(from: URL(string: "https://example.com/receipt.png")!)
        }
    }
}
