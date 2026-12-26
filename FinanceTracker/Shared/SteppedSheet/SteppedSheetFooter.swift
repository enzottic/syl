import SageKit
import SwiftUI

struct SteppedSheetFooter: View {
    let primaryTitle: LocalizedStringKey
    let primaryIdentifier: String
    var isPrimaryDisabled = false
    let onPrimary: () -> Void
    var backIdentifier = "back-button"
    var onBack: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            if let onBack {
                Button(action: onBack) {
                    Text("Back")
                        .font(.headline)
                        .frame(minWidth: 52, minHeight: 48)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.roundedRectangle(radius: 22))
                .accessibilityIdentifier(backIdentifier)
            }
            Button(action: onPrimary) {
                Text(primaryTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(.onSage)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.roundedRectangle(radius: 22))
            .tint(.sage)
            .disabled(isPrimaryDisabled)
            .accessibilityIdentifier(primaryIdentifier)
        }
    }
}
