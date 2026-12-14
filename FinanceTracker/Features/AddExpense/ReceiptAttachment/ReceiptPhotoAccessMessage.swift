import SwiftUI

struct ReceiptPhotoAccessMessage<Actions: View>: View {
    let title: LocalizedStringKey
    let systemImage: String
    let description: LocalizedStringKey
    @ViewBuilder var actions: Actions

    var body: some View {
        ScrollView {
            ContentUnavailableView {
                Label(title, systemImage: systemImage)
            } description: {
                Text(description)
            } actions: {
                actions
            }
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .contentMargins(.bottom, 72, for: .scrollContent)
        .scrollIndicators(.hidden)
    }
}

extension ReceiptPhotoAccessMessage where Actions == EmptyView {
    init(title: LocalizedStringKey, systemImage: String, description: LocalizedStringKey) {
        self.init(title: title, systemImage: systemImage, description: description) { EmptyView() }
    }
}
