#if os(iOS)
import Photos
import PhotosUI
#endif
import SwiftUI

#if os(macOS)
typealias ReceiptImage = NSImage
#else
typealias ReceiptImage = UIImage
#endif

enum ReceiptSource: Equatable {
    case file(Data)
    #if os(iOS)
    case photo(PhotosPickerItem)
    case asset(PHAsset)
    case camera(ReceiptImage)
    #endif

    func image() async throws -> ReceiptImage {
        #if os(iOS)
        let data: Data?
        switch self {
        case .camera(let image):
            return image
        case .file(let bytes):
            return try Self.fileImage(bytes)
        case .photo(let item):
            data = try await item.loadTransferable(type: Data.self)
        case .asset(let asset):
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            data = await withCheckedContinuation { continuation in
                PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                    continuation.resume(returning: data)
                }
            }
        }
        try Task.checkCancellation()
        guard let data, let image = ReceiptImage(data: data) else { throw ReceiptParserError.invalidPhoto }
        return image
        #else
        switch self {
        case .file(let bytes): return try Self.fileImage(bytes)
        }
        #endif
    }

    private static func fileImage(_ data: Data) throws -> ReceiptImage {
        guard let image = ReceiptImage(data: data) else { throw ReceiptParserError.invalidFile }
        return image
    }
}
