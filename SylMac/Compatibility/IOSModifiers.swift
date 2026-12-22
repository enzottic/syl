import SwiftUI

// Shared screens use iOS-only modifiers that mean nothing on a Mac. These stand-ins keep `#if` out of those screens.

enum IOSTitleDisplayMode { case automatic, inline, large }
enum IOSKeyboardType { case numberPad, decimalPad }
enum IOSListSectionSpacing { case compact }
enum IOSAutocapitalization { case never, words, sentences }

extension View {
    func navigationBarTitleDisplayMode(_ mode: IOSTitleDisplayMode) -> some View { self }
    func keyboardType(_ type: IOSKeyboardType) -> some View { self }
    func listSectionSpacing(_ spacing: IOSListSectionSpacing) -> some View { self }
    func listRowSpacing(_ spacing: CGFloat?) -> some View { self }
    func textInputAutocapitalization(_ style: IOSAutocapitalization) -> some View { self }
}

extension ToolbarItemPlacement {
    static var topBarLeading: ToolbarItemPlacement { .navigation }
    static var topBarTrailing: ToolbarItemPlacement { .primaryAction }
    static var bottomBar: ToolbarItemPlacement { .automatic }
    static var title: ToolbarItemPlacement { .principal }
}

extension ToolbarPlacement {
    static var navigationBar: ToolbarPlacement { .windowToolbar }
}
