import Foundation

@Observable
class SnapshotManager {
    static let shared = SnapshotManager(snapshot: WatchSnapshotCache.load())
    
    var snapshot: WatchSnapshot? = nil
    /// Holds the preview fixture's clock still so its week and pace stay current.
    var previewDate: Date?

    init(snapshot: WatchSnapshot? = nil) {
        self.snapshot = snapshot
    }
    
    func updateSnapshot(to snapshot: WatchSnapshot) {
        self.snapshot = snapshot
    }

    static var preview: SnapshotManager {
        let manager = SnapshotManager()
        manager.showPreview()
        return manager
    }

    func showPreview() {
        snapshot = .preview
        previewDate = WatchSnapshot.preview.generatedAt
    }
}
