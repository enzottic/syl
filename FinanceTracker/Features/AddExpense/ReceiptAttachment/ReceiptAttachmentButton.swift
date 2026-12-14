import SwiftUI

struct ReceiptButtonBounds: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct ReceiptAttachmentButton: View {
    let state: ReceiptAttachmentState
    let isBusy: Bool
    var onOpen: () -> Void = {}

    var body: some View {
        Button {
            onOpen()
            state.openMenu()
        } label: {
            ReceiptAttachmentIcon(isBusy: isBusy)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        // Match the collapsed overlay so switching layers doesn't cause a visible jump.
        .glassEffect(.regular.interactive(), in: .circle)
        .disabled(isBusy)
        .accessibilityLabel(isBusy ? "Reading receipt" : "Import receipt")
        .accessibilityIdentifier("receipt-attachment-button")
        .opacity(state.isPresented ? 0 : 1)
        .anchorPreference(key: ReceiptButtonBounds.self, value: .bounds) { $0 }
    }
}

struct ReceiptAttachmentIcon: View {
    static let size: CGFloat = 44
    var isBusy = false

    var body: some View {
        ZStack {
            if isBusy {
                ProgressView()
                    .transition(.opacity.combined(with: .scale(scale: 0.6)))
            } else {
                Image(systemName: "receipt")
                    .font(.system(size: 17, weight: .medium))
                    .transition(.opacity.combined(with: .scale(scale: 0.6)))
            }
        }
        .frame(width: Self.size, height: Self.size)
    }
}
