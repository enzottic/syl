import SwiftUI
import Photos

/// An inline PhotosPicker forces the sheet to full screen. The separate
/// "All Photos" picker works even without library access.
struct ReceiptPhotoGrid: View {
    let onBack: () -> Void
    let onSelect: (PHAsset) -> Void
    let onAllPhotos: () -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var library = ReceiptPhotoLibrary()
    @State private var isSelectingPhotos = false
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 3)

    var body: some View {
        ZStack {
            Color(.systemBackground)
            content
        }
        .overlay(alignment: .bottom) {
            HStack {
                ReceiptPanelBackButton(action: onBack)
                Spacer()
                Button(action: onAllPhotos) {
                    Text("All Photos")
                        .font(.headline)
                        .padding(.horizontal, 12)
                        .frame(height: ReceiptPanelBackButton.labelHeight)
                }
                .receiptPanelGlassButtonStyle()
                .accessibilityIdentifier("receipt-panel-all-photos")
            }
            .padding(20)
        }
        .background { LimitedLibraryPicker(isPresented: $isSelectingPhotos) }
        .task { await library.load() }
        .task(id: library.hasAccess) { await library.observeChanges() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { library.refresh() }
        }
    }

    @ViewBuilder private var content: some View {
        switch library.status {
        case .authorized, .limited:
            if library.count > 0 {
                grid
            } else if library.status == .limited {
                ReceiptPhotoAccessMessage(
                    title: "No Photos Selected",
                    systemImage: "photo.badge.plus",
                    description: "Choose which photos Syl can see, or use All Photos to pick any receipt."
                ) {
                    Button("Select Photos", action: selectPhotos)
                        .accessibilityIdentifier("receipt-photos-select")
                }
            } else {
                ReceiptPhotoAccessMessage(
                    title: "No Photos",
                    systemImage: "photo.on.rectangle",
                    description: "Photos you take or save will appear here."
                )
            }
        case .denied:
            ReceiptPhotoAccessMessage(
                title: "Photo Access Off",
                systemImage: "hand.raised",
                description: "Allow Photos access for Syl in Settings, or use All Photos to pick a receipt without giving access."
            ) {
                Button("Open Settings", action: openSettings)
                    .accessibilityIdentifier("receipt-photos-open-settings")
            }
        case .restricted:
            ReceiptPhotoAccessMessage(
                title: "Photo Access Restricted",
                systemImage: "lock",
                description: "Photos access is restricted on this device. Use All Photos to pick a receipt."
            )
        default:
            EmptyView()
        }
    }

    private var grid: some View {
        ScrollView {
            if library.status == .limited {
                ReceiptLimitedAccessBanner(onSelectPhotos: selectPhotos, onOpenSettings: openSettings)
            }
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(0..<library.count, id: \.self) { index in
                    if let asset = library.asset(at: index) {
                        Button { onSelect(asset) } label: {
                            ReceiptPhotoThumbnail(asset: asset)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(accessibilityLabel(for: asset))
                        // Library changes shift indices; a new asset needs a fresh thumbnail.
                        .id(asset.localIdentifier)
                    }
                }
            }
        }
        .contentMargins(.bottom, 92, for: .scrollContent)
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("receipt-photo-grid")
    }

    private func selectPhotos() {
        isSelectingPhotos = true
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }

    private func accessibilityLabel(for asset: PHAsset) -> String {
        guard let date = asset.creationDate else { return "Photo" }
        return "Photo, \(date.formatted(date: .abbreviated, time: .shortened))"
    }
}

private struct ReceiptPhotoThumbnail: View {
    let asset: PHAsset

    @Environment(\.displayScale) private var displayScale
    @State private var side: CGFloat = 0
    @State private var image: UIImage?
    @State private var hasFullQualityImage = false
    @State private var requestID: PHImageRequestID?

    var body: some View {
        Color.white.opacity(0.06)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipped()
            .contentShape(.rect)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                side = width
                requestImage()
            }
            .onAppear(perform: requestImage)
            .onDisappear {
                if let requestID { PHImageManager.default().cancelImageRequest(requestID) }
                requestID = nil
            }
    }

    private func requestImage() {
        guard side > 0, !hasFullQualityImage, requestID == nil else { return }
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        let pixels = side * displayScale
        requestID = PHImageManager.default().requestImage(
            for: asset,
            targetSize: CGSize(width: pixels, height: pixels),
            contentMode: .aspectFill,
            options: options
        ) { result, info in
            guard let result else { return }
            image = result
            hasFullQualityImage = info?[PHImageResultIsDegradedKey] as? Bool != true
        }
    }
}
