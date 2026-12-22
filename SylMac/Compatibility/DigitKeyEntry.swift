import SwiftUI

extension View {
    /// Lets the hardware keyboard drive an on-screen keypad.
    func digitKeyEntry(_ digits: Binding<String>) -> some View {
        modifier(DigitKeyEntry(digits: digits))
    }
}

private struct DigitKeyEntry: ViewModifier {
    @Binding var digits: String
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focusable()
            .focusEffectDisabled()
            .focused($isFocused)
            .onKeyPress(characters: .decimalDigits) { press in
                digits += press.characters
                return .handled
            }
            .onKeyPress(.delete) {
                digits = String(digits.dropLast())
                return .handled
            }
            .onAppear { isFocused = true }
    }
}
