import OSLog
import SwiftUI
import SwiftData
import SageKit
import PhotosUI

struct AddExpenseSheet: View {
    enum AddExpenseStep: Int {
        case name, amount, category, date, details, split, shareLink
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(AppConfiguration.self) private var config
    @Environment(AppRouter.self) private var appRouter
    @Query(sort: \ExpenseTag.name) private var allTags: [ExpenseTag]

    @State private var draft: ExpenseEntryDraft
    @State private var currentStep: AddExpenseStep = .name
    @State private var errorMessage: String?
    @State private var isChangingStep = false
    @State private var isSaving = false
    @State private var receipt: ReceiptSource?
    @State private var attachment = ReceiptAttachmentState()
    @State private var showPhotoLibrary = false
    @State private var photoItem: PhotosPickerItem?
    @State private var recentSuggestions: [Expense] = []
    @State private var aiSuggestedTagID: UUID?
    @State private var showDiscardConfirmation = false
    @State private var split: SplitDraft?
    @State private var shared: SharedSplit?
    @FocusState private var isNameFocused: Bool
    @FocusState private var isNoteFocused: Bool
    @FocusState private var splitFocus: SplitPage.Field?

    private var isBusy: Bool { isSaving || receipt != nil }

    init(expense: Expense? = nil, receiptData: Data? = nil) {
        _draft = State(initialValue: ExpenseEntryDraft(expense: expense))
        _receipt = State(initialValue: receiptData.map(ReceiptSource.file))
    }

    var body: some View {
        SteppedSheet(step: currentStep.rawValue,
                     expandsForOverlay: attachment.mode.isExpanded,
                     onDismissAttempt: requestDismissal) {
            VStack(spacing: 20) {
                pageContent
            }
            .background {
                Button("Cancel", action: requestDismissal)
                    .keyboardShortcut(.cancelAction)
                    .hidden()
                    .accessibilityHidden(true)
            }
        } footer: {
            if let shared {
                SplitLinkFooter(shared: shared, onDone: requestDismissal)
            } else {
                SteppedSheetFooter(
                    primaryTitle: primaryButton.title,
                    primaryIdentifier: primaryButton.identifier,
                    isPrimaryDisabled: currentStep == .split && split?.problem != nil,
                    onPrimary: advanceStep,
                    backIdentifier: "expense-back-button",
                    onBack: currentStep == .name ? nil : { previousStep() }
                )
            }
        }
        .background {
            // The keyboard can make the split pages full height, where the system background is as white as the cards.
            if currentStep == .split || currentStep == .shareLink {
                Color.sageBackground.ignoresSafeArea()
            }
        }
        .disabled(isBusy)
        .allowsHitTesting(!attachment.isPresented && !isChangingStep)
        .accessibilityHidden(attachment.isPresented)
        .overlay {
            ReceiptAttachmentOverlay(
                state: attachment,
                isBusy: receipt != nil,
                onSelectAsset: { readReceipt(.asset($0)) },
                onCapture: { readReceipt(.camera($0)) },
                onAllPhotos: { showPhotoLibrary = true }
            )
            .ignoresSafeArea()
            .allowsHitTesting(attachment.isPresented)
        }
        .onChange(of: attachment.isPresented) { _, presented in
            if presented { AccessibilityNotification.ScreenChanged().post() }
        }
        .interactiveDismissDisabled(attachment.isPresented || needsDiscardConfirmation)
        .confirmationDialog("Discard expense?", isPresented: $showDiscardConfirmation, titleVisibility: .visible) {
            Button("Discard Expense", role: .destructive) { dismiss() }
                .accessibilityIdentifier("discard-expense-button")
            Button("Keep Editing", role: .cancel) {}
                .accessibilityIdentifier("keep-editing-expense-button")
        } message: {
            Text("The details you've entered will be lost.")
        }
        .errorAlert("Expense", message: $errorMessage)
        .photosPicker(isPresented: $showPhotoLibrary, selection: $photoItem, matching: .images)
        .onChange(of: allTags.map(\.id), initial: true) { draft.dropDeletedTags(keeping: allTags) }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            readReceipt(.photo(item))
            photoItem = nil
        }
        .task(id: receipt) {
            guard let receipt else { return }
            AccessibilityNotification.Announcement("Reading receipt").post()
            do {
                let parsed = try await ReceiptParser.parse(receipt, tags: allTags)
                guard !Task.isCancelled else { return }
                draft.apply(parsed, tags: allTags)
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
            self.receipt = nil
        }
        .task(id: draft.name) {
            do {
                try await Task.sleep(for: .milliseconds(300))
                let matches = try ExpenseSuggestionHistory.recentDistinctMatches(
                    for: draft.name, limit: dynamicTypeSize.isAccessibilitySize ? 1 : 3, in: modelContext
                )
                withAnimation(pageAnimation) { recentSuggestions = matches }
            } catch is CancellationError {
                return
            } catch {
                recentSuggestions = []
                Logger().error("Unable to load expense suggestions: \(error.localizedDescription, privacy: .private)")
            }
        }
        .task(id: suggestionName) {
            guard let name = suggestionName, draft.acceptsTagSuggestion,
                  let suggestion = await TagSuggestionService().suggestTag(
                    forExpenseNamed: name, tags: allTags, in: modelContext, mode: config.smartTaggingMode
                  ), !Task.isCancelled, suggestionName == name, draft.acceptsTagSuggestion else { return }
            draft.applySuggestedTag(suggestion.tag)
            aiSuggestedTagID = suggestion.source == .ai ? suggestion.tag.id : nil
        }
        .onChange(of: draft.amount) {
            if let amount = draft.amount, amount < 0 { draft.isRecurring = false }
        }
        .onChange(of: draft.tags) { _, tags in
            if !tags.contains(where: { $0.id == aiSuggestedTagID }) { aiSuggestedTagID = nil }
        }
        .onDisappear {
            attachment.cameraSession.stop()
            if shared != nil { showSavedToast() }
        }
    }

    private var primaryButton: (title: LocalizedStringKey, identifier: String) {
        switch currentStep {
        case .details: (isSaving ? "Saving…" : "Save Expense", "save-expense-button")
        case .split: ("Save & Share", "save-split-button")
        default: ("Next", "expense-next-button")
        }
    }

    private var pageAnimation: Animation? { reduceMotion ? nil : .smooth(duration: 0.3) }

    @ViewBuilder private var pageContent: some View {
        switch currentStep {
        case .name:
            if isNameFocused && !recentSuggestions.isEmpty {
                ExpenseEntrySuggestions(expenses: recentSuggestions, currencyCode: config.ledgerCurrencyCode, onSelect: applySuggestion)
                    .transition(.opacity)
            }
            ExpenseNamePage(name: $draft.name, nameFocus: $isNameFocused, onSubmit: advanceStep) { receiptMenu }
        case .amount:
            ExpenseAmountPage(amount: $draft.amount, onSubmit: advanceStep)
        case .category:
            ExpenseCategoryPage(category: $draft.category)
        case .date:
            ExpenseDatePage(date: $draft.date, isRecurring: $draft.isRecurring,
                            frequency: $draft.recurrenceFrequency, allowsRecurrence: (draft.amount ?? 0) > 0)
        case .details:
            ExpenseDetailsPage(allTags: allTags, tags: $draft.tags, note: $draft.note,
                               isNoteFocused: $isNoteFocused, aiSuggestedTagID: aiSuggestedTagID,
                               onSplit: draft.canSplit(currencyCode: config.ledgerCurrencyCode) ? { startSplit() } : nil)
        case .split:
            if let split = Binding($split) {
                let current = split.wrappedValue
                SplitPage(
                    draft: split,
                    outcome: "This will save as \(current.currencyString(current.payerShare)), not \(current.currencyString(current.total)).",
                    focus: $splitFocus
                )
            }
        case .shareLink:
            if let shared { SplitLinkPage(split: shared.split) }
        }
    }

    @ViewBuilder private var receiptMenu: some View {
        if ReceiptParser.isAvailable {
            ReceiptAttachmentButton(state: attachment, isBusy: receipt != nil, onOpen: clearFocus)
        }
    }

    private func readReceipt(_ source: ReceiptSource) {
        guard !isBusy else { return }
        attachment.close()
        receipt = source
    }

    private func applySuggestion(_ expense: Expense) {
        draft.apply(expense)
        clearFocus()
    }

    private var suggestionName: String? {
        switch currentStep {
        case .amount, .category, .date: draft.name
        case .name, .details, .split, .shareLink: nil
        }
    }

    private func clearFocus() {
        isNameFocused = false
        isNoteFocused = false
        splitFocus = nil
    }

    private func advanceStep() {
        guard !isBusy, shared == nil, !isChangingStep, !attachment.isPresented else { return }
        if currentStep == .name {
            guard !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                errorMessage = "Please enter an expense name"
                return
            }
        }
        if currentStep == .amount {
            guard let amount = draft.amount, MonetaryAmount.isValid(amount, currencyCode: config.ledgerCurrencyCode) else {
                errorMessage = MonetaryAmount.validationMessage
                return
            }
        }
        switch currentStep {
        case .details, .split:
            clearFocus()
            saveExpense()
        default:
            guard let next = AddExpenseStep(rawValue: currentStep.rawValue + 1) else { return }
            changeStep(to: next)
        }
    }

    private func startSplit() {
        guard !isBusy, !isChangingStep, !attachment.isPresented, let amount = draft.amount,
              let split = SplitDraft(expenseName: draft.name, amount: amount, date: draft.date,
                                     currencyCode: config.ledgerCurrencyCode, keepingPeopleFrom: split) else { return }
        self.split = split
        changeStep(to: .split)
        AccessibilityNotification.ScreenChanged().post()
    }

    private var isUntouched: Bool {
        currentStep == .name && draft.name.isEmpty && !draft.hasChanges
    }

    private var needsDiscardConfirmation: Bool { shared == nil && !isUntouched }

    private func requestDismissal() {
        guard !isSaving, !attachment.isPresented else { return }
        clearFocus()
        if needsDiscardConfirmation { showDiscardConfirmation = true } else { dismiss() }
    }

    private func previousStep() {
        guard !isBusy, !isChangingStep, !attachment.isPresented,
              let previous = AddExpenseStep(rawValue: currentStep.rawValue - 1) else { return }
        changeStep(to: previous)
    }

    private func changeStep(to step: AddExpenseStep) {
        clearFocus()
        // Focus clears after this update, too late to keep the sheet from scrolling the next page to the old field.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        isChangingStep = true
        withAnimation(pageAnimation) {
            currentStep = step
        } completion: {
            isChangingStep = false
        }
    }

    private func saveExpense() {
        do {
            isSaving = true
            let store = ExpenseStore(modelContainer: modelContext.container)
            if currentStep == .split, let split {
                let saved = try store.save(draft, splitting: split)
                saved.expense.donateIntent(currencyCode: split.currencyCode)
                shared = saved.shared
                isSaving = false
                changeStep(to: .shareLink)
                AccessibilityNotification.ScreenChanged().post()
            } else {
                try store.save(draft, currencyCode: config.ledgerCurrencyCode)
                draft.donateIntent(currencyCode: config.ledgerCurrencyCode)
                dismiss()
                showSavedToast()
            }
        } catch {
            isSaving = false
            errorMessage = ExpenseEntryDraft.saveErrorMessage(for: error)
        }
    }

    private func showSavedToast() {
        appRouter.showToast(SageToast(message: "Expense saved", kind: .success))
    }
}

#Preview {
    Text("Expense entry")
        .sheet(isPresented: .constant(true)) { AddExpenseSheet() }
        .environmentInjection()
}
