import CoreData
import Foundation
import OSLog
import SageKit
import SwiftData

@MainActor
final class RecurringExpenseCoordinator {
    private static let logger = Logger(
        subsystem: "me.enzottic.FinanceTracker",
        category: "RecurringExpenses"
    )

    private let modelContext: ModelContext
    private let cloudKitEnabled: Bool
    private var maintenanceTask: Task<Void, Never>?
    private var hasAttemptedMaintenance = false
    private var retryDelay: Duration = .seconds(5)
    private var importIsActive = false

    init(modelContainer: ModelContainer, cloudKitEnabled: Bool) {
        self.modelContext = ModelContext(modelContainer)
        self.modelContext.autosaveEnabled = false
        self.cloudKitEnabled = cloudKitEnabled
    }

    func start() {
        // Wait for the initial import, but allow an offline device to start too.
        scheduleMaintenance(after: cloudKitEnabled ? .seconds(30) : .zero)
    }

    func becameActive() {
        if hasAttemptedMaintenance && !importIsActive { scheduleMaintenance(after: .seconds(1)) }
    }

    func handleImportEvent(_ event: NSPersistentCloudKitContainer.Event) {
        importIsActive = event.endDate == nil
        if importIsActive {
            maintenanceTask?.cancel()
        } else {
            scheduleMaintenance(after: event.succeeded ? .milliseconds(500) : .seconds(5))
        }
    }

    private func scheduleMaintenance(after delay: Duration) {
        maintenanceTask?.cancel()
        maintenanceTask = Task { [weak self] in
            do { try await Task.sleep(for: delay) } catch { return }
            guard !Task.isCancelled, let self, !self.importIsActive else { return }
            self.runMaintenance()
        }
    }

    private func runMaintenance() {
        hasAttemptedMaintenance = true
        
        do {
            let result = try RecurringExpenseService(modelContext: modelContext)
                .generateAllExpenses(through: .now)
            retryDelay = .seconds(5)

            Self.logger.info(
                "Recurring maintenance completed. Generated: \(result.generatedCount), skipped: \(result.skippedCount), repaired: \(result.repair.removedCount)."
            )

            if result.repair.conflictCount > 0 {
                Self.logger.notice("Kept the latest edit for \(result.repair.conflictCount) conflicting recurring expenses.")
            }
            
            // Also handles rules becoming due while the app stays in the foreground.
            let now = Date.now
            let rules = try modelContext.fetch(FetchDescriptor<RecurringExpenseRule>())
            let nextDue = rules.compactMap { $0.nextOccurrence(after: now) }.min()
            let seconds = min(3_600, max(1, nextDue?.timeIntervalSince(now) ?? 3_600))
            
            scheduleMaintenance(after: .seconds(seconds))
            
        } catch {
            Self.logger.error(
                "Recurring maintenance failed: \(error.localizedDescription, privacy: .private(mask: .hash))"
            )
            scheduleMaintenance(after: retryDelay)
            retryDelay = min(retryDelay * 2, .seconds(300))
        }
    }
}
