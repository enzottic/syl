import SageKit
import SwiftData
import SwiftUI

struct DataDeletionSection: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var modelContext
    @Environment(LedgerUpdates.self) private var ledgerUpdates: LedgerUpdates?

    @Binding var activeDataOperation: DataDeletion?
    @State private var showExpenseDeletionOptions = false
    @State private var showFullResetConfirmation = false

    private var isChangingData: Bool { activeDataOperation != nil }

    var body: some View {
        Section {
            Button(role: .destructive) {
                showExpenseDeletionOptions = true
            } label: {
                SettingsListItem(text: "Delete Expense Data", icon: "trash.fill", color: .red)
                    .foregroundStyle(.red)
            }
            .disabled(isChangingData)
            .alert("Choose What to Delete", isPresented: $showExpenseDeletionOptions) {
                Button("Delete Expenses Only", role: .destructive) {
                    Task { await performDataOperation(.expensesOnly) }
                }
                .disabled(isChangingData)
                Button("Delete Expenses and Recurring Rules", role: .destructive) {
                    Task { await performDataOperation(.expensesAndRecurringRules) }
                }
                .disabled(isChangingData)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Delete expenses saved on this device and sync their deletions to iCloud when available. Recurring rules can create expenses again unless you also delete them. iCloud updates take time; records not yet downloaded may remain in iCloud. This cannot be undone.")
            }

            Button(role: .destructive) {
                showFullResetConfirmation = true
            } label: {
                SettingsListItem(text: "Delete All Data", icon: "trash.circle.fill", color: .red)
                    .foregroundStyle(.red)
            }
            .disabled(isChangingData)
            .alert("Delete All Data?", isPresented: $showFullResetConfirmation) {
                Button("Delete All Data", role: .destructive) {
                    Task { await performDataOperation(.fullReset) }
                }
                .disabled(isChangingData)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Delete expenses, recurring rules, tags, settings, and any legacy CSV export stored in Syl on this device. Syl also requests deletion of synced records and preferences in iCloud when available. iCloud updates take time; records not yet downloaded may remain. If iCloud access is disabled, cloud data may return when access is restored. Backups and other exported copies must be deleted separately. This cannot be undone.")
            }
        } footer: {
            Text("Delete All Data also removes settings and any legacy CSV export stored in Syl. Copies saved or shared outside Syl are not deleted.")
        }
    }

    private func performDataOperation(_ operation: DataDeletion) async {
        guard activeDataOperation == nil else { return }
        activeDataOperation = operation
        router.showToast(SageToast(message: operation.progressMessage + "…", kind: .progress))
        defer { activeDataOperation = nil }

        await Task.yield()

        do {
            try operation.perform(in: modelContext)
            var cloudPreferencesQueued = true
            if operation == .fullReset {
                cloudPreferencesQueued = config.resetAllSettings()
                // Send the empty ledger before onboarding pauses Watch delivery.
                ledgerUpdates?.publish()
                UserDefaults.standard.removeObject(forKey: "hasOpenedAppOnce")
                for key in ["dashboardShowsRemaining", "statsShowsNeedsLine", "statsShowsWantsLine", "statsShowsSavingsLine"] {
                    UserDefaults.standard.removeObject(forKey: key)
                }
            }

            router.showToast(SageToast(
                message: cloudPreferencesQueued ? operation.successMessage
                    : "Local data deleted. iCloud preference reset is unconfirmed. Try Delete All Data again when iCloud is available.",
                kind: cloudPreferencesQueued ? .success : .error
            ))
        } catch {
            // Only pending model changes can be rolled back, not an already-removed CSV.
            modelContext.rollback()
            router.showToast(SageToast(message: operation.failureMessage, kind: .error))
        }
    }
}

extension DataDeletion {
    var progressMessage: String {
        switch self {
        case .expensesOnly: "Deleting expenses"
        case .expensesAndRecurringRules: "Deleting expenses and recurring rules"
        case .fullReset: "Deleting all data"
        }
    }

    var successMessage: String {
        switch self {
        case .expensesOnly: "All expenses deleted. Recurring rules are still active."
        case .expensesAndRecurringRules: "All expenses and recurring rules deleted."
        case .fullReset: "Syl data and settings deleted. External copies are unchanged."
        }
    }

    var failureMessage: String {
        switch self {
        case .expensesOnly: "Syl could not delete the expenses. Check storage and try again."
        case .expensesAndRecurringRules: "Syl could not delete the expenses and recurring rules. Check storage and try again."
        case .fullReset: "Syl could not finish deleting all data. Some data may already be removed. Check storage and try again."
        }
    }
}
