import SageKit
import SwiftData
import SwiftUI

struct AcceptSplitSheet: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.modelContext) private var modelContext
    let split: ExpenseSplit

    var body: some View {
        AcceptSplitSteps(
            split: split, ledgerCurrencyCode: config.ledgerCurrencyCode,
            draft: ExpenseEntryDraft(split: split, store: ExpenseStore(modelContainer: modelContext.container))
        )
        // Start over if another device changes the currency, so an entered amount is never read in the new one.
        .id(config.ledgerCurrencyCode)
    }
}

private struct AcceptSplitSteps: View {
    private enum Step: Int { case share, amount, confirm }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(AppConfiguration.self) private var config
    @Environment(AppRouter.self) private var appRouter
    @Query(sort: \ExpenseTag.name) private var allTags: [ExpenseTag]

    let split: ExpenseSplit
    let ledgerCurrencyCode: String

    @State private var draft: ExpenseEntryDraft
    @State private var share: ExpenseSplit.Share?
    @State private var selectedStep: Step?
    @State private var isChangingStep = false
    @State private var isFinished = false
    @State private var errorMessage: String?
    @State private var aiSuggestedTagID: UUID?
    @State private var showDiscardConfirmation = false

    init(split: ExpenseSplit, ledgerCurrencyCode: String, draft: ExpenseEntryDraft) {
        self.split = split
        self.ledgerCurrencyCode = ledgerCurrencyCode
        _draft = State(initialValue: draft)
        _share = State(initialValue: split.shares.count == 1 ? split.shares.first : nil)
    }

    private var steps: [Step] {
        var steps: [Step] = []
        if split.shares.count > 1 { steps.append(.share) }
        if needsAmount { steps.append(.amount) }
        return steps + [.confirm]
    }

    private var currentStep: Step { selectedStep ?? steps[0] }

    private var ledgerAmount: Double? {
        share.flatMap { split.ledgerAmount(of: $0, ledgerCurrencyCode: ledgerCurrencyCode) }
    }

    private var needsAmount: Bool { share != nil && ledgerAmount == nil }

    private var hasChanges: Bool { draft.hasChosenCategoryOrTags || (needsAmount && draft.amount != nil) }

    var body: some View {
        SteppedSheet(step: currentStep.rawValue, onDismissAttempt: requestDismissal) {
            pageContent
                .background {
                    Button("Cancel", action: requestDismissal)
                        .keyboardShortcut(.cancelAction)
                        .hidden()
                        .accessibilityHidden(true)
                }
        } footer: {
            SteppedSheetFooter(
                primaryTitle: currentStep == .confirm ? "Add Expense" : "Next",
                primaryIdentifier: currentStep == .confirm ? "save-expense-button" : "expense-next-button",
                isPrimaryDisabled: !canAdvance,
                onPrimary: advanceStep,
                backIdentifier: "expense-back-button",
                onBack: currentStep == steps.first ? nil : { changeStep(by: -1) }
            )
        }
        .disabled(isFinished)
        .allowsHitTesting(!isChangingStep)
        .interactiveDismissDisabled(hasChanges)
        .confirmationDialog("Discard expense?", isPresented: $showDiscardConfirmation, titleVisibility: .visible) {
            Button("Discard Expense", role: .destructive) { dismiss() }
                .accessibilityIdentifier("discard-expense-button")
            Button("Keep Editing", role: .cancel) {}
                .accessibilityIdentifier("keep-editing-expense-button")
        } message: {
            Text("The details you've entered will be lost.")
        }
        .errorAlert("Expense", message: $errorMessage)
        .onChange(of: share, initial: true) { draft.amount = ledgerAmount }
        .onChange(of: allTags.map(\.id), initial: true) { draft.dropDeletedTags(keeping: allTags) }
        .onChange(of: draft.tags) { _, tags in
            if !tags.contains(where: { $0.id == aiSuggestedTagID }) { aiSuggestedTagID = nil }
        }
        .task {
            guard let suggestion = await TagSuggestionService().suggestTag(
                forExpenseNamed: draft.name, tags: allTags, in: modelContext, mode: config.smartTaggingMode
            ), !Task.isCancelled, draft.acceptsTagSuggestion else { return }
            draft.applySuggestedTag(suggestion.tag)
            aiSuggestedTagID = suggestion.source == .ai ? suggestion.tag.id : nil
        }
    }

    @ViewBuilder private var pageContent: some View {
        switch currentStep {
        case .share:
            SplitSharePage(split: split, selection: $share)
        case .amount:
            if let share {
                ExpenseAmountPage(
                    amount: $draft.amount, title: ExpenseSplit.amountQuestion(ledgerCurrencyCode: ledgerCurrencyCode),
                    explanation: split.amountExplanation(for: share, ledgerCurrencyCode: ledgerCurrencyCode),
                    allowsRefund: false, onSubmit: advanceStep
                )
            }
        case .confirm:
            if let share {
                SplitConfirmationPage(draft: $draft, shareDescription: split.description(of: share),
                                      allTags: allTags, aiSuggestedTagID: aiSuggestedTagID)
            }
        }
    }

    private var canAdvance: Bool {
        switch currentStep {
        case .share: share != nil
        case .amount, .confirm:
            MonetaryAmount.isValid(draft.amount ?? 0, currencyCode: ledgerCurrencyCode, requiresPositive: true)
        }
    }

    private func advanceStep() {
        guard canAdvance, !isFinished, !isChangingStep else { return }
        if currentStep == .confirm { save() } else { changeStep(by: 1) }
    }

    private func changeStep(by offset: Int) {
        guard !isChangingStep, let index = steps.firstIndex(of: currentStep),
              steps.indices.contains(index + offset) else { return }
        isChangingStep = true
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) {
            selectedStep = steps[index + offset]
        } completion: {
            isChangingStep = false
        }
    }

    private func requestDismissal() {
        guard !isFinished else { return }
        if hasChanges { showDiscardConfirmation = true } else { dismiss() }
    }

    private func save() {
        guard let share else { return }
        do {
            // Not donated to Siri, which could suggest it again and add a second copy.
            try ExpenseStore(modelContainer: modelContext.container)
                .save(draft, id: share.id, currencyCode: ledgerCurrencyCode)
            finish("Expense saved")
        } catch ExpenseStore.WriteError.expenseAlreadyAdded {
            finish("Already added")
        } catch {
            errorMessage = ExpenseEntryDraft.saveErrorMessage(for: error)
        }
    }

    private func finish(_ message: String) {
        isFinished = true
        dismiss()
        appRouter.showToast(SageToast(message: message, kind: .success))
    }
}

#Preview {
    let split = try! ExpenseSplit(
        name: "Taco night", day: ExpenseSplit.Day("2026-12-19")!, currencyCode: "USD", total: 90,
        shares: [.init(name: "Sam", amount: 30), .init(name: "Alex", amount: 30)]
    )
    Text("Split")
        .sheet(isPresented: .constant(true)) { AcceptSplitSheet(split: split) }
        .environmentInjection()
}
