import AppIntents
import OSLog
import SwiftUI
import SwiftData
import SageKit
import PhotosUI

struct AddExpenseSheet: View {
    enum AddExpenseStep: Int {
        case name, amount, category, date, details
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
    @FocusState private var isNameFocused: Bool
    @FocusState private var isNoteFocused: Bool

    private var isBusy: Bool { isSaving || receipt != nil }

    init(expense: Expense? = nil, receiptData: Data? = nil) {
        _draft = State(initialValue: ExpenseEntryDraft(expense: expense))
        _receipt = State(initialValue: receiptData.map(ReceiptSource.file))
    }

    var body: some View {
        ExpenseEntrySheetLayout(step: currentStep.rawValue,
                                expandsForOverlay: attachment.mode.isExpanded,
                                onDismissAttempt: requestDismissal) {
            VStack(spacing: 20) {
                pageContent
            }
            .background {
                Button("Cancel", action: requestDismissal)
                    .keyboardShortcut(.cancelAction)
                    .disabled(isSaving)
                    .hidden()
                    .accessibilityHidden(true)
            }
        } footer: {
            HStack(spacing: 12) {
                if currentStep != .name {
                    Button(action: previousStep) {
                        Text("Back")
                            .font(.headline)
                            .frame(minWidth: 52, minHeight: 48)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.roundedRectangle(radius: 22))
                    .accessibilityIdentifier("expense-back-button")
                }
                Button(action: advanceStep) {
                    Text(isSaving ? "Saving…" : currentStep == .details ? "Save Expense" : "Next")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(.onSage)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.roundedRectangle(radius: 22))
                .tint(.sage)
                .accessibilityIdentifier(currentStep == .details ? "save-expense-button" : "expense-next-button")
            }
        }
        .disabled(isBusy)
        .allowsHitTesting(!attachment.isPresented && !isChangingStep)
        .accessibilityHidden(attachment.isPresented)
        .overlayPreferenceValue(ReceiptButtonBounds.self) { bounds in
            ReceiptAttachmentOverlay(
                state: attachment,
                buttonBounds: bounds,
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
        .interactiveDismissDisabled(attachment.isPresented || !isUntouched)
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
                applyReceipt(parsed)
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
            guard let name = suggestionName, draft.tags.isEmpty,
                  let suggestion = await TagSuggestionService().suggestTag(
                    forExpenseNamed: name, tags: allTags, in: modelContext, mode: config.smartTaggingMode
                  ), !Task.isCancelled, suggestionName == name, draft.tags.isEmpty else { return }
            draft.tags = [suggestion.tag]
            aiSuggestedTagID = suggestion.source == .ai ? suggestion.tag.id : nil
        }
        .onChange(of: draft.amount) {
            if let amount = draft.amount, amount < 0 { draft.isRecurring = false }
        }
        .onDisappear { attachment.tearDown() }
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
                               isNoteFocused: $isNoteFocused, aiSuggestedTagID: aiSuggestedTagID)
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
        draft.name = expense.name
        draft.amount = expense.amount
        draft.category = expense.category
        draft.tags = expense.tags ?? []
        clearFocus()
    }

    private var suggestionName: String? {
        currentStep == .name || currentStep == .details ? nil : draft.name
    }

    private func clearFocus() {
        isNameFocused = false
        isNoteFocused = false
    }

    private func advanceStep() {
        guard !isBusy, !isChangingStep, !attachment.isPresented else { return }
        if currentStep == .name {
            guard !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                errorMessage = "Please enter an expense name"
                return
            }
        }
        if currentStep == .amount {
            guard let amount = draft.amount, MonetaryAmount.isValid(amount, currencyCode: config.ledgerCurrencyCode) else {
                errorMessage = MonetaryAmount.validationMessage(currencyCode: config.ledgerCurrencyCode)
                return
            }
        }
        if let next = AddExpenseStep(rawValue: currentStep.rawValue + 1) {
            changeStep(to: next)
        } else {
            clearFocus()
            saveExpense()
        }
    }

    private var isUntouched: Bool {
        currentStep == .name && draft.name.isEmpty && !draft.hasChanges
    }

    private func requestDismissal() {
        guard !isSaving, !attachment.isPresented else { return }
        clearFocus()
        if isUntouched { dismiss() } else { showDiscardConfirmation = true }
    }

    private func previousStep() {
        guard !isBusy, !isChangingStep, !attachment.isPresented,
              let previous = AddExpenseStep(rawValue: currentStep.rawValue - 1) else { return }
        changeStep(to: previous)
    }

    private func changeStep(to step: AddExpenseStep) {
        clearFocus()
        isChangingStep = true
        withAnimation(pageAnimation) {
            currentStep = step
        } completion: {
            isChangingStep = false
        }
    }

    private func saveExpense() {
        guard !isSaving else { return }
        do {
            isSaving = true
            try ExpenseStore(modelContainer: modelContext.container).save(draft, currencyCode: config.ledgerCurrencyCode)
            if let amount = draft.amount { donateAddExpense(amount: amount) }
            dismiss()
            appRouter.showToast(SageToast(message: "Expense saved", kind: .success))
        } catch {
            isSaving = false
            errorMessage = error is ExpenseEntryDraft.ValidationError || error is ExpenseStore.WriteError
                ? error.localizedDescription : "Syl could not save this expense. Check available storage and try again."
        }
    }

    /// Recurring expenses aren't donated: the Add Expense intent can't describe them.
    private func donateAddExpense(amount: Double) {
        guard !draft.isRecurring else { return }
        let intent = AddExpenseAppIntent(donating: draft, amount: amount, currencyCode: config.ledgerCurrencyCode)
        Task { _ = try? await IntentDonationManager.shared.donate(intent: intent) }
    }

    private func applyReceipt(_ parsed: ParsedExpense) {
        draft.name = parsed.name
        draft.amount = parsed.price
        if let rawDate = parsed.date {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd"
            if let date = formatter.date(from: rawDate) { draft.date = date }
        }
        draft.category = ExpenseCategory.allCases.first { $0.rawValue.lowercased() == parsed.category.lowercased() } ?? .needs
        if let tagName = parsed.tag,
           let tag = allTags.first(where: { $0.name == tagName && !$0.isHiddenFromExpenseEntry }) {
            draft.tags = [tag]
        }
    }
}

#Preview {
    Text("Expense entry")
        .sheet(isPresented: .constant(true)) { AddExpenseSheet() }
        .environmentInjection()
}
