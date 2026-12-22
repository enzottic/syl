import SwiftUI

/// Opens the system character viewer and delivers the chosen emoji.
struct EmojiKeyboardField: NSViewRepresentable {
    @Binding var emoji: String
    @Binding var isFocused: Bool

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.delegate = context.coordinator
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.textColor = .clear
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        guard isFocused else { return }
        DispatchQueue.main.async { [coordinator = context.coordinator] in
            guard coordinator.parent.isFocused else { return }
            if field.currentEditor() == nil { field.window?.makeFirstResponder(field) }
            NSApp.orderFrontCharacterPalette(nil)
            // Closing the viewer isn't reported, so reset now to let the next click open it again.
            coordinator.parent.isFocused = false
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: EmojiKeyboardField

        init(parent: EmojiKeyboardField) {
            self.parent = parent
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            let candidate = field.stringValue.last
            field.stringValue = ""
            guard let candidate, candidate.isEmoji else { return }
            parent.emoji = String(candidate)
            parent.isFocused = false
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            parent.isFocused = false
        }
    }
}
