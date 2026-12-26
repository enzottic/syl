import SageKit
import SwiftUI

struct SplitLinkFooter: View {
    let shared: SharedSplit
    let onDone: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onDone) {
                Text("Done")
                    .font(.headline)
                    .frame(minWidth: 52, minHeight: 48)
            }
            .buttonStyle(.glass)
            .accessibilityIdentifier("split-done-button")
            SplitShareLink(shared: shared) {
                Label("Share Link", systemImage: "square.and.arrow.up")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(.onSage)
            }
            .buttonStyle(.glassProminent)
            .tint(.sage)
        }
        .buttonBorderShape(.roundedRectangle(radius: 22))
        .fontDesign(.rounded)
        .tint(.sageTint)
    }
}
