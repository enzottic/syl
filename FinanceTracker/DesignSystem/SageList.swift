import SwiftUI

/// List in Syl's card style: plain section headers over the page background.
struct SageList<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        styledList
            .scrollContentBackground(.hidden)
            .textCase(nil)
    }

    #if os(macOS)
    private var styledList: some View {
        Form { content }
            .formStyle(.cards)
    }
    #else
    private var styledList: some View {
        List {
            content.listRowBackground(Color.cardBackground)
        }
    }
    #endif
}
