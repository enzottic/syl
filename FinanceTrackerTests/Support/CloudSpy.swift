import Foundation

final class CloudSpy: NSObject, CloudPreferenceStore {
    enum Operation: Hashable {
        case read(String), write(String), remove(String), synchronize
    }
    var values: [String: Any] = [:]
    var operations: [Operation] = []
    var synchronizationResult = true
    var onSynchronize: (() -> Void)?
    var writtenKeys: [String] {
        operations.compactMap { if case .write(let key) = $0 { key } else { nil } }
    }

    func object(forKey key: String) -> Any? {
        operations.append(.read(key))
        return values[key]
    }

    func set(_ value: Any?, forKey key: String) {
        operations.append(.write(key))
        values[key] = value
    }

    func removeObject(forKey key: String) {
        operations.append(.remove(key))
        values.removeValue(forKey: key)
    }

    func synchronize() -> Bool {
        operations.append(.synchronize)
        onSynchronize?()
        return synchronizationResult
    }
}

@MainActor
func drainNotifications() async {
    await withCheckedContinuation { continuation in
        DispatchQueue.main.async { continuation.resume() }
    }
}
