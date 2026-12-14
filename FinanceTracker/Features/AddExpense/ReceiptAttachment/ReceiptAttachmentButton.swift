import SwiftUI

/// The receipt button on the name page. It only reports its frame and opens the
/// menu; the sheet-level overlay draws the morphing shape on top of it.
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
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            state.buttonFrame = frame
        }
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
