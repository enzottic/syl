import SwiftUI
import SageKit

struct SageList<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        List {
            content.listRowBackground(Color.cardBackground)
        }
        .scrollContentBackground(.hidden)
        .textCase(nil)
    }
}
