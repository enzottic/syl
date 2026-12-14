import Photos
import PhotosUI
import SwiftUI

enum ReceiptSource: Equatable {
    case file(Data)
    case photo(PhotosPickerItem)
    case asset(PHAsset)
    case camera(UIImage)

    func image() async throws -> UIImage {
        let data: Data?
        switch self {
        case .camera(let image):
            return image
        case .file(let bytes):
            guard let image = UIImage(data: bytes) else { throw ReceiptParserError.invalidFile }
            return image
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
        guard let data, let image = UIImage(data: data) else { throw ReceiptParserError.invalidPhoto }
        return image
    }
}
