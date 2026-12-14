import Photos

/// PhotoKit calls observers on a background queue. The grid reads the stream on the main actor.
nonisolated final class ReceiptPhotoLibraryObserver: NSObject, PHPhotoLibraryChangeObserver, Sendable {
    private let continuation: AsyncStream<PHChange>.Continuation

    init(continuation: AsyncStream<PHChange>.Continuation) {
        self.continuation = continuation
    }

    func photoLibraryDidChange(_ changeInstance: PHChange) {
        continuation.yield(changeInstance)
    }
}
