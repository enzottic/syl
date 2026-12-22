import SwiftUI
import SageKit

struct DataStoreRecoveryView: View {
    let error: any Swift.Error

    @Environment(\.openURL) private var openURL
    @State private var hasPausedCloudSync = false

    private var fallbackAlsoFailed: Bool {
        if case .unavailableWithoutCloudSync = error as? SageModelContainer.Error { return true }
        return false
    }

    private var canPauseCloudSync: Bool { SageModelContainer.supportsCloudSync && !fallbackAlsoFailed }

    private var errorCode: String {
        var error = error as NSError
        if case let .unavailableWithoutCloudSync(underlying) = self.error as? SageModelContainer.Error {
            error = underlying
        }
        return "\(error.domain) \(error.code)"
    }

    private var supportURL: URL? {
        SupportEmail.url(subject: "Syl can't open its data", includeBuild: false, detail: errorCode)
    }

    var body: some View {
        ContentUnavailableView {
            Label("Your data could not open", systemImage: "externaldrive.badge.exclamationmark")
        } description: {
            VStack(spacing: 12) {
                if hasPausedCloudSync {
                    #if os(macOS)
                    Text("Quit Syl and open it again. Syl will open your data without iCloud sync, and try iCloud again each time it opens.")
                    #else
                    Text("Close Syl from the App Switcher and open it again. Syl will open your data without iCloud sync, and try iCloud again each time it opens.")
                    #endif
                } else if fallbackAlsoFailed {
                    Text("Syl couldn't open your data, even without iCloud sync. Contact support so we can help you get it back.")
                } else {
                    Text("Check that your device has free storage, then close Syl and open it again.")
                }
                Text("Don't delete Syl. Deleting the app removes data that hasn't synced to iCloud.")
                    .fontWeight(.semibold)
                Text("Error: \(errorCode)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        } actions: {
            if canPauseCloudSync && !hasPausedCloudSync {
                Button("Open Without iCloud Sync") {
                    SageModelContainer.isCloudSyncPaused = true
                    hasPausedCloudSync = true
                }
                .buttonStyle(.borderedProminent)
            }
            if let supportURL {
                Button("Contact Support") { openURL(supportURL) }
            }
        }
    }
}
