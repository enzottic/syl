import SwiftUI

/// On iPad, `.form` would cap the expanded overlay at the standard form height.
struct SteppedSheetPresentationSizing: PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        let form = FormPresentationSizing.form.proposedSize(for: root, context: context)
        return ProposedViewSize(width: form.width, height: .infinity)
    }
}
