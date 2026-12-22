import AppKit

/// Reopens Syl in front, which is the only way to release an iCloud request that macOS is holding.
@MainActor
enum AppRelauncher {
    static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
        Task {
            // The new copy doesn't finish launching until this one quits, so watch for its process instead.
            for _ in 0..<100 where otherInstances.isEmpty {
                try? await Task.sleep(for: .milliseconds(50))
            }
            if !otherInstances.isEmpty { NSApp.terminate(nil) }
        }
    }

    /// Keeps two copies from syncing the same ledger. Call this before opening the store.
    static func waitForPreviousInstance(timeout: Duration = .seconds(10)) {
        let others = otherInstances
        let deadline = ContinuousClock.now + timeout
        while others.contains(where: isRunning), ContinuousClock.now < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
    }

    private static var otherInstances: [pid_t] {
        guard let identifier = Bundle.main.bundleIdentifier else { return [] }
        return NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            .map(\.processIdentifier)
            .filter { $0 != ProcessInfo.processInfo.processIdentifier }
    }

    private static func isRunning(_ pid: pid_t) -> Bool {
        kill(pid, 0) == 0 || errno != ESRCH
    }
}
