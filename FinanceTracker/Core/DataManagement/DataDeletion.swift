import Foundation
import SageKit
import SwiftData

@MainActor
enum DataDeletion {
    case expensesOnly
    case expensesAndRecurringRules
    case fullReset

    static let didDelete = Notification.Name("DataDeletion.didDelete")

    func perform(in context: ModelContext, fileManager: FileManager = .default) throws {
        if self == .fullReset { try removeLocalFiles(using: fileManager) }

        // Bulk deletion only sees persisted rows and can bypass ModelContext.didSave.
        if context.hasChanges { try context.save() }
        try context.delete(model: Expense.self)
        defer { NotificationCenter.default.post(name: Self.didDelete, object: context) }
        if self != .expensesOnly {
            try context.delete(model: RecurringExpenseRule.self)
        }
        if self == .fullReset {
            try context.delete(model: ExpenseTag.self)
            try context.delete(model: ExpenseAccount.self)
        }
        try context.save()
    }

    private func removeLocalFiles(using fileManager: FileManager) throws {
        let documents = try fileManager.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        let exportURL = documents.appendingPathComponent("sage-export.csv")
        do {
            let attributes = try fileManager.attributesOfItem(atPath: exportURL.path)
            let type = attributes[.type] as? FileAttributeType

            // Never recursively remove a directory, even if it has the export's filename.
            guard type == .typeRegular || type == .typeSymbolicLink else {
                throw CocoaError(.fileWriteInvalidFileName)
            }
            try fileManager.removeItem(at: exportURL)
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            // There may still be shared receipts even when no export exists.
        }

        let inbox = documents.appending(path: "Inbox", directoryHint: .isDirectory)
        let files: [URL]
        do {
            files = try fileManager.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil)
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return
        }
        for file in files { try fileManager.removeItem(at: file) }
    }
}
