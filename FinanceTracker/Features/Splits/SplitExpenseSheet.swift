import SageKit
import SwiftUI

/// Splits an expense that's already saved.
struct SplitExpenseSheet: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    /// Set when the app should go somewhere else. This sheet clears it and may ask before leaving.
    @Binding var requestedDestination: AppRouter.Destination?
    let onLeave: (AppRouter.Destination) -> Void
    let save: (SplitDraft) throws -> SharedSplit

    @State private var draft: SplitDraft
    @State private var shared: SharedSplit?
    @State private var showDiscardConfirmation = false
    @State private var destinationAfterDiscard: AppRouter.Destination?
    @State private var errorMessage: String?
    @FocusState private var focus: SplitPage.Field?

    init(
        draft: SplitDraft, requestedDestination: Binding<AppRouter.Destination?>,
        onLeave: @escaping (AppRouter.Destination) -> Void,
        save: @escaping (SplitDraft) throws -> SharedSplit
    ) {
        _draft = State(initialValue: draft)
        _requestedDestination = requestedDestination
        self.onLeave = onLeave
        self.save = save
    }

    var body: some View {
        layout
            .interactiveDismissDisabled(needsConfirmation)
            .confirmationDialog("Discard split?", isPresented: $showDiscardConfirmation, titleVisibility: .visible) {
                Button("Discard Split", role: .destructive) { close(to: destinationAfterDiscard) }
                    .accessibilityIdentifier("discard-split-button")
                Button("Keep Editing", role: .cancel) {}
                    .accessibilityIdentifier("keep-editing-split-button")
            } message: {
                Text("Your expense will stay unchanged.")
            }
            .errorAlert("Could not split expense", message: $errorMessage)
            .onChange(of: requestedDestination) { _, destination in
                guard let destination else { return }
                requestedDestination = nil
                requestDismissal(to: destination)
            }
    }

    #if os(macOS)
    private var layout: some View {
        ScrollView {
            page.padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .macSheetSize(width: 420, height: 480)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(shared == nil ? "Cancel" : "Done", action: { requestDismissal() })
                    .accessibilityIdentifier(shared == nil ? "cancel-split-button" : "split-done-button")
            }
            ToolbarItem(placement: .confirmationAction) {
                if let shared {
                    SplitShareLink(shared: shared) { Text("Share Link…") }
                } else {
                    Button("Save & Share", action: saveAndShare)
                        .disabled(draft.problem != nil)
                        .accessibilityIdentifier("save-split-button")
                }
            }
        }
    }
    #else
    private var layout: some View {
        SteppedSheet(step: shared == nil ? 0 : 1, onDismissAttempt: { requestDismissal() }) {
            page
                .background {
                    Button("Cancel", action: { requestDismissal() })
                        .keyboardShortcut(.cancelAction)
                        .hidden()
                        .accessibilityHidden(true)
                }
        } footer: {
            if let shared {
                SplitLinkFooter(shared: shared, onDone: { requestDismissal() })
            } else {
                SteppedSheetFooter(primaryTitle: "Save & Share", primaryIdentifier: "save-split-button",
                                   isPrimaryDisabled: draft.problem != nil, onPrimary: saveAndShare)
            }
        }
        // The keyboard can make this sheet full height, where the system background is as white as the cards.
        .presentationBackground(.sageBackground)
    }
    #endif

    @ViewBuilder private var page: some View {
        if let shared {
            SplitLinkPage(split: shared.split)
        } else {
            SplitPage(
                draft: $draft,
                outcome: "Your expense changes from \(draft.currencyString(draft.total)) to \(draft.currencyString(draft.payerShare)).",
                focus: $focus
            )
        }
    }

    private var needsConfirmation: Bool { shared == nil && !draft.isUntouched }

    private func requestDismissal(to destination: AppRouter.Destination? = nil) {
        focus = nil
        if needsConfirmation {
            destinationAfterDiscard = destination
            showDiscardConfirmation = true
        } else {
            close(to: destination)
        }
    }

    private func close(to destination: AppRouter.Destination?) {
        if let destination { onLeave(destination) }
        dismiss()
    }

    private func saveAndShare() {
        guard shared == nil else { return }
        focus = nil
        do {
            let result = try save(draft)
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { shared = result }
            AccessibilityNotification.ScreenChanged().post()
        } catch {
            errorMessage = ExpenseEntryDraft.saveErrorMessage(for: error)
        }
    }
}
