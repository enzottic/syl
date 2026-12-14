import SwiftUI
import Photos

struct ReceiptAttachmentOverlay: View {
    let state: ReceiptAttachmentState
    let isBusy: Bool
    var onSelectAsset: (PHAsset) -> Void
    var onCapture: (UIImage) -> Void
    var onAllPhotos: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var menuHeight: CGFloat = 128

    private static let menuWidth: CGFloat = 240
    private static let expandedInset: CGFloat = 8

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let button = buttonFrame(in: proxy)
            let expanded = expandedFrame(in: size)
            let rect = frame(for: state.mode, button: button, expanded: expanded)

            if state.isPresented {
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .contentShape(.rect)
                        .onTapGesture {
                            if state.mode == .menu { state.close() }
                        }
                        .accessibilityHidden(true)

                    panel(rect: rect, expanded: expanded)
                        .frame(width: rect.width, height: rect.height, alignment: .topTrailing)
                        .clipShape(shape(for: state.mode, button: button))
                        .glassEffect(.regular, in: shape(for: state.mode, button: button))
                        .offset(x: rect.minX, y: rect.minY)
                        .accessibilityElement(children: .contain)
                        .accessibilityAddTraits(.isModal)
                        .accessibilityAction(.escape) {
                            state.mode.isExpanded ? state.back() : state.close()
                        }
                }
                .animation(state.expandAnimation, value: size)
                .animation(state.expandAnimation, value: button)
            }
        }
        .onChange(of: reduceMotion, initial: true) { _, value in state.reduceMotion = value }
    }

    private func panel(rect: CGRect, expanded: CGRect) -> some View {
        ZStack(alignment: .topTrailing) {
            ReceiptAttachmentIcon(isBusy: isBusy)
                .opacity(state.mode == .closed ? 1 : 0)
                .accessibilityHidden(true)

            menu
                .opacity(state.mode == .menu ? 1 : 0)
                .blur(radius: state.mode == .menu ? 0 : 6)

            // Keep the panel at its final size so the camera and grid don't reflow as it opens.
            ZStack {
                if state.mode == .photos {
                    ReceiptPhotoGrid(onBack: state.back, onSelect: onSelectAsset, onAllPhotos: onAllPhotos)
                        .transition(.opacity)
                }
                if state.mode == .camera {
                    ReceiptCameraView(camera: state.cameraSession, onBack: state.back, onCapture: onCapture)
                        .transition(.opacity)
                }
            }
            .frame(width: expanded.width, height: expanded.height)
        }
    }

    private var menu: some View {
        VStack(spacing: 0) {
            cameraRow
            ReceiptAttachmentMenuRow(title: "Photos", systemImage: "photo.on.rectangle") {
                state.show(.photos)
            }
            .accessibilityIdentifier("receipt-menu-photos")
        }
        .padding(8)
        .frame(width: Self.menuWidth)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { menuHeight = $0 }
        .allowsHitTesting(state.mode == .menu)
        .accessibilityHidden(state.mode != .menu)
    }

    @ViewBuilder private var cameraRow: some View {
        switch state.cameraAvailability {
        case .available:
            ReceiptAttachmentMenuRow(title: "Camera", systemImage: "camera") {
                state.show(.camera)
            }
            .accessibilityIdentifier("receipt-menu-camera")
        case .unavailable(let reason):
            Menu {
                Section("Camera Not Available") {
                    if let reason { Text(reason) }
                }
            } label: {
                ReceiptAttachmentMenuRowLabel(title: "Camera", systemImage: "camera")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("receipt-menu-camera")
        }
    }

    // The button scrolls in a separate host, and a floating sheet can scale both hosts.
    private func buttonFrame(in proxy: GeometryProxy) -> CGRect {
        let bounds = proxy.frame(in: .global)
        let frame = state.globalButtonFrame.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        guard !bounds.isEmpty else { return frame }
        return frame.applying(CGAffineTransform(scaleX: proxy.size.width / bounds.width,
                                                y: proxy.size.height / bounds.height))
    }

    private func frame(for mode: ReceiptAttachmentState.Mode, button: CGRect, expanded: CGRect) -> CGRect {
        switch mode {
        case .closed:
            return button
        case .menu:
            let x = max(Self.expandedInset, button.maxX - Self.menuWidth)
            return CGRect(x: x, y: button.minY, width: Self.menuWidth, height: menuHeight)
        case .photos, .camera:
            return expanded
        }
    }

    private func expandedFrame(in size: CGSize) -> CGRect {
        CGRect(x: Self.expandedInset, y: Self.expandedInset,
               width: max(0, size.width - Self.expandedInset * 2),
               height: max(0, size.height - Self.expandedInset * 2))
    }

    private func shape(for mode: ReceiptAttachmentState.Mode, button: CGRect) -> RoundedRectangle {
        switch mode {
        case .closed: RoundedRectangle(cornerRadius: max(button.height / 2, 1), style: .continuous)
        case .menu: RoundedRectangle(cornerRadius: 30, style: .continuous)
        case .photos, .camera: RoundedRectangle(cornerRadius: 40, style: .continuous)
        }
    }
}

private struct ReceiptAttachmentMenuRow: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ReceiptAttachmentMenuRowLabel(title: title, systemImage: systemImage)
        }
        .buttonStyle(.plain)
    }
}

private struct ReceiptAttachmentMenuRowLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .medium))
                .frame(width: 40, height: 40)
                .background(.fill.tertiary, in: .circle)
            Text(title)
                .font(.body)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 56)
        .contentShape(.rect)
    }
}

struct ReceiptPanelBackButton: View {
    static let labelHeight: CGFloat = 40

    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 20, weight: .semibold))
                .frame(width: Self.labelHeight, height: Self.labelHeight)
        }
        .buttonBorderShape(.circle)
        .receiptPanelGlassButtonStyle()
        .accessibilityLabel("Back")
        .accessibilityIdentifier("receipt-panel-back")
    }
}

extension View {
    // Plain glass can leave white labels unreadable over a bright receipt.
    func receiptPanelGlassButtonStyle() -> some View {
        buttonStyle(.glass(.regular.tint(.black.opacity(0.4))))
            .foregroundStyle(.primary)
            .environment(\.colorScheme, .dark)
    }
}
