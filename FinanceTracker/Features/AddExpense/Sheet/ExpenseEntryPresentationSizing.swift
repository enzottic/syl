import SwiftUI

/// On iPad, `.form` would cap the expanded receipt panel at the standard form height.
struct ExpenseEntryPresentationSizing: PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        let form = FormPresentationSizing.form.proposedSize(for: root, context: context)
        return ProposedViewSize(width: form.width, height: .infinity)
    }
}
