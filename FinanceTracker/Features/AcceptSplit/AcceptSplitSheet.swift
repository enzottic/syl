import SageKit
import SwiftData
import SwiftUI

struct AcceptSplitSheet: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.modelContext) private var modelContext
    let split: ExpenseSplit

    var body: some View {
        AcceptSplitSteps(acceptance: SplitAcceptance(
            split: split, ledgerCurrencyCode: config.ledgerCurrencyCode,
            store: ExpenseStore(modelContainer: modelContext.container)
        ))
        // Start over if another device changes the currency, so an entered amount is never read in the new one.
        .id(config.ledgerCurrencyCode)
    }
}

private struct AcceptSplitSteps: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(AppConfiguration.self) private var config
    @Environment(AppRouter.self) private var appRouter
    @Query(sort: \ExpenseTag.name) private var allTags: [ExpenseTag]

    @State private var acceptance: SplitAcceptance
    @State private var currentStep: SplitAcceptance.Step
    @State private var isChangingStep = false
    @State private var isFinished = false
    @State private var errorMessage: String?
    @State private var aiSuggestedTagID: UUID?
    @State private var showDiscardConfirmation = false

    init(acceptance: SplitAcceptance) {
        _acceptance = State(initialValue: acceptance)
        _currentStep = State(initialValue: acceptance.steps[0])
    }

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
                onBack: currentStep == acceptance.steps.first ? nil : { changeStep(by: -1) }
            )
        }
        .disabled(isFinished)
        .allowsHitTesting(!isChangingStep)
        .interactiveDismissDisabled(acceptance.hasChanges)
        .confirmationDialog("Discard expense?", isPresented: $showDiscardConfirmation, titleVisibility: .visible) {
            Button("Discard Expense", role: .destructive) { dismiss() }
                .accessibilityIdentifier("discard-expense-button")
            Button("Keep Editing", role: .cancel) {}
                .accessibilityIdentifier("keep-editing-expense-button")
        } message: {
            Text("The details you've entered will be lost.")
        }
        .errorAlert("Expense", message: $errorMessage)
        .onChange(of: allTags.map(\.id), initial: true) { acceptance.draft.dropDeletedTags(keeping: allTags) }
        .onChange(of: acceptance.draft.tags) { _, tags in
            if !tags.contains(where: { $0.id == aiSuggestedTagID }) { aiSuggestedTagID = nil }
        }
        .task {
            guard let suggestion = await TagSuggestionService().suggestTag(
                forExpenseNamed: acceptance.draft.name, tags: allTags, in: modelContext, mode: config.smartTaggingMode
            ), !Task.isCancelled, acceptance.draft.acceptsTagSuggestion else { return }
            acceptance.draft.applySuggestedTag(suggestion.tag)
            aiSuggestedTagID = suggestion.source == .ai ? suggestion.tag.id : nil
        }
    }

    @ViewBuilder private var pageContent: some View {
        switch currentStep {
        case .share:
            SplitSharePage(acceptance: $acceptance)
        case .amount:
            ExpenseAmountPage(amount: $acceptance.draft.amount, title: acceptance.amountQuestion,
                              explanation: acceptance.amountExplanation, allowsRefund: false, onSubmit: advanceStep)
        case .confirm:
            SplitConfirmationPage(acceptance: $acceptance, allTags: allTags, aiSuggestedTagID: aiSuggestedTagID)
        }
    }

    private var canAdvance: Bool {
        switch currentStep {
        case .share: acceptance.share != nil
        case .amount: acceptance.isAmountValid
        case .confirm: true
        }
    }

    private func advanceStep() {
        guard canAdvance, !isFinished, !isChangingStep else { return }
        if currentStep == .confirm { save() } else { changeStep(by: 1) }
    }

    private func changeStep(by offset: Int) {
        let steps = acceptance.steps
        guard !isChangingStep, let index = steps.firstIndex(of: currentStep),
              steps.indices.contains(index + offset) else { return }
        isChangingStep = true
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) {
            currentStep = steps[index + offset]
        } completion: {
            isChangingStep = false
        }
    }

    private func requestDismissal() {
        guard !isFinished else { return }
        if acceptance.hasChanges { showDiscardConfirmation = true } else { dismiss() }
    }

    private func save() {
        do {
            // Not donated to Siri, which could suggest it again and add a second copy.
            try acceptance.save(in: ExpenseStore(modelContainer: modelContext.container))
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
