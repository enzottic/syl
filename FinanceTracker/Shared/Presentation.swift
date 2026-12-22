import SwiftUI

extension Binding {
    func isPresent<Item>() -> Binding<Bool> where Value == Item? {
        Binding<Bool>(get: { wrappedValue != nil }, set: { if !$0 { wrappedValue = nil } })
    }
}

extension View {
    /// Mac sheets have no detents, and scrolling content gives them no size of its own.
    @ViewBuilder
    func macSheetSize(width: CGFloat, height: CGFloat) -> some View {
        #if os(macOS)
        frame(width: width, height: height)
        #else
        self
        #endif
    }

    func errorAlert(_ title: LocalizedStringKey, message: Binding<String?>) -> some View {
        alert(title, isPresented: message.isPresent(), presenting: message.wrappedValue) { _ in
            Button("OK", role: .cancel) {}
        } message: { text in
            Text(text)
        }
    }
}

extension ToolbarItemPlacement {
    #if os(macOS)
    static let sheetLeading = ToolbarItemPlacement.cancellationAction
    static let sheetTrailing = ToolbarItemPlacement.confirmationAction
    #else
    static let sheetLeading = ToolbarItemPlacement.topBarLeading
    static let sheetTrailing = ToolbarItemPlacement.topBarTrailing
    #endif
}
