import Foundation
import Testing

@MainActor
struct CloudSyncMonitorTests {
    @Test func syncWithoutProgressIsReportedAsDelayed() async throws {
        let monitor = CloudSyncMonitor(delayThreshold: .milliseconds(20))
        let event = UUID()
        monitor.update(event, endDate: nil, error: nil)
        #expect(monitor.state == .syncing)
        try await Task.sleep(for: .milliseconds(300))
        #expect(monitor.state == .delayed)
    }

    @Test func finishingClearsTheDelay() async throws {
        let monitor = CloudSyncMonitor(delayThreshold: .milliseconds(20))
        let event = UUID()
        let finished = Date.now
        monitor.update(event, endDate: nil, error: nil)
        monitor.update(event, endDate: finished, error: nil)
        try await Task.sleep(for: .milliseconds(300))
        #expect(monitor.state == .synced(finished))
    }

    @Test func finishedExportDoesNotHideAStalledImport() async throws {
        let monitor = CloudSyncMonitor(delayThreshold: .milliseconds(20))
        let (importEvent, export, finished) = (UUID(), UUID(), Date.now)
        monitor.update(importEvent, endDate: nil, error: nil)
        monitor.update(export, endDate: nil, error: nil)
        monitor.update(export, endDate: finished, error: nil)
        #expect(monitor.state == .syncing)
        try await Task.sleep(for: .milliseconds(300))
        #expect(monitor.state == .delayed)
        monitor.update(importEvent, endDate: finished, error: nil)
        #expect(monitor.state == .synced(finished))
    }
}
