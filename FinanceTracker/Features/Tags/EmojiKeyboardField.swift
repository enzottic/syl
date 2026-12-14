import SwiftUI

/// iOS can't present the emoji keyboard directly. If it's disabled in Settings,
/// UIKit falls back to a normal keyboard, so the delegate still validates input.
final class EmojiUITextField: UITextField {
    // Don't let UIKit restore another field's keyboard over the requested input mode.
    override var textInputContextIdentifier: String? { "sage.emoji-field" }

    override var textInputMode: UITextInputMode? {
        UITextInputMode.activeInputModes.first { $0.primaryLanguage == "emoji" }
    }
}

/// Hosts the keyboard behind a visible button and delivers one emoji per focus.
struct EmojiKeyboardField: UIViewRepresentable {
    @Binding var emoji: String
    @Binding var isFocused: Bool

    func makeUIView(context: Context) -> EmojiUITextField {
        let field = EmojiUITextField()
        field.delegate = context.coordinator
        field.tintColor = .clear
        field.textColor = .clear
        field.backgroundColor = .clear
        field.autocorrectionType = .no
        field.text = emoji
        return field
    }

    func updateUIView(_ field: EmojiUITextField, context: Context) {
        context.coordinator.parent = self
        if isFocused, !field.isFirstResponder {
            field.becomeFirstResponder()
        } else if !isFocused, field.isFirstResponder {
            field.resignFirstResponder()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: EmojiKeyboardField

        init(parent: EmojiKeyboardField) {
            self.parent = parent
        }

        func textField(
            _ textField: UITextField,
            shouldChangeCharactersIn range: NSRange,
            replacementString string: String
        ) -> Bool {
            guard let candidate = string.last, candidate.isEmoji else { return false }
            textField.text = String(candidate)
            parent.emoji = String(candidate)
            parent.isFocused = false
            return false
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            parent.isFocused = false
        }
    }
}

extension Character {
    // Digits, # and * have the Unicode emoji property because they can start keycap sequences.
    var isEmoji: Bool {
        guard let scalar = unicodeScalars.first else { return false }
        return scalar.properties.isEmoji && (scalar.value > 0x238C || unicodeScalars.count > 1)
    }
}
