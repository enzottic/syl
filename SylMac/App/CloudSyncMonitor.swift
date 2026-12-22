import CoreData
import SageKit
import SwiftUI

@MainActor @Observable
final class CloudSyncMonitor {
    enum State: Equatable {
        case off, connecting, syncing, delayed, synced(Date), failed(String)
    }

    private(set) var state: State
    @ObservationIgnored private let delayThreshold: Duration
    @ObservationIgnored private var delayTimers: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var delayedEvents: Set<UUID> = []
    @ObservationIgnored private var observer: (any NSObjectProtocol)?

    init(delayThreshold: Duration = .seconds(60)) {
        self.delayThreshold = delayThreshold
        guard SageModelContainer.supportsCloudSync, !SageModelContainer.isRunningWithoutCloudSync else {
            state = .off
            return
        }
        state = .connecting
        observer = NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: .main
        ) { [weak self] notification in
            guard let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                    as? NSPersistentCloudKitContainer.Event else { return }
            MainActor.assumeIsolated { self?.update(event.identifier, endDate: event.endDate, error: event.error) }
        }
    }

    /// Imports and exports overlap, so one finishing says nothing about the others.
    func update(_ event: UUID, endDate: Date?, error: (any Error)?) {
        delayTimers.removeValue(forKey: event)?.cancel()
        delayedEvents.remove(event)
        if endDate == nil, error == nil { startDelayTimer(for: event) }

        if let error {
            state = .failed(error.localizedDescription)
        } else if !delayedEvents.isEmpty {
            state = .delayed
        } else if !delayTimers.isEmpty {
            state = .syncing
        } else if let endDate {
            state = .synced(endDate)
        }
    }

    /// On battery, macOS can hold a background app's iCloud request for hours without reporting anything.
    private func startDelayTimer(for event: UUID) {
        delayTimers[event] = Task { [weak self, delayThreshold] in
            try? await Task.sleep(for: delayThreshold)
            guard !Task.isCancelled else { return }
            self?.delayTimers[event] = nil
            self?.delayedEvents.insert(event)
            self?.state = .delayed
        }
    }

    var summary: String {
        switch state {
        case .off: "iCloud sync is off"
        case .connecting: "Connecting to iCloud…"
        case .syncing: "Syncing…"
        case .delayed: "Waiting to sync"
        case .synced(let date): "Synced \(date.formatted(date: .omitted, time: .shortened))"
        case .failed: "iCloud sync failed"
        }
    }

    var detail: String {
        switch state {
        case .failed(let message): return message
        case .delayed: return "Delayed by macOS"
        default: break
        }
        return CloudKitEnvironment.current == .development && state != .off ? "Development iCloud database" : ""
    }

    var symbol: String {
        switch state {
        case .off: "icloud.slash"
        case .connecting, .syncing: "arrow.trianglehead.2.clockwise.rotate.90.icloud"
        case .delayed: "clock.badge.exclamationmark"
        case .synced: "checkmark.icloud"
        case .failed: "exclamationmark.icloud"
        }
    }

    isolated deinit {
        observer.map(NotificationCenter.default.removeObserver)
    }
}

struct CloudSyncLabel: View {
    @Environment(CloudSyncMonitor.self) private var cloudSync

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                VStack(alignment: .leading) {
                    Text(cloudSync.summary)
                    if !cloudSync.detail.isEmpty { Text(cloudSync.detail) }
                }
            } icon: {
                Image(systemName: cloudSync.symbol)
            }
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .help(cloudSync.detail)

            if cloudSync.state == .delayed {
                Button("Sync Now", action: AppRelauncher.relaunch)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Reopens Syl to sync right away. Otherwise, Syl syncs when your Mac is plugged in.")
            }
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}
