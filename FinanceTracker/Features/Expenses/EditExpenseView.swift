import SwiftUI
import SwiftData
import SageKit

struct EditExpenseView: View {
    enum Presentation: Equatable {
        case pushed(SageTab)
        case sheet
    }

    @Environment(AppConfiguration.self) private var config
    @Environment(\.self) private var environment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppRouter.self) private var appRouter

    let expense: Expense
    let presentation: Presentation

    @State private var draft: ExpenseEntryDraft
    @State private var saveErrorMessage: String?
    @State private var showingRecurringRuleConfirmation = false
    @State private var showDiscardConfirmation = false
    @State private var destinationAfterDiscard: AppRouter.Destination?
    @State private var split: SplitDraft?
    @State private var destinationDuringSplit: AppRouter.Destination?
    @State private var destinationAfterSplit: AppRouter.Destination?

    init(expense: Expense, presentation: Presentation) {
        self.expense = expense
        self.presentation = presentation
        _draft = State(initialValue: ExpenseEntryDraft(expense: expense))
    }

    var body: some View {
        ScrollView {
            ExpenseInfoForm(draft: $draft, onSplit: startSplit)
                .frame(maxWidth: 520)
                .padding(.top, presentation == .sheet ? 4 : 16)
                .padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        #if os(iOS)
        .background {
            Color.sageBackground
                .overlay(alignment: .top) {
                    DaylightBackground()
                        .frame(height: presentation == .sheet ? 280 : 320)
                }
                .ignoresSafeArea()
            if presentation == .sheet {
                SheetDismissAttemptHandler { requestDismissal() }
            }
        }
        #endif
        .interactiveDismissDisabled(presentation == .sheet && draft.hasChanges)
        .navigationTitle("Edit Expense")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        // Hiding the system back button also disables swipe-back.
        .navigationBarBackButtonHidden(draft.hasChanges)
        .toolbar {
            if presentation == .sheet {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { requestDismissal() }
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("cancel-edit-expense-button")
                }
            } else if draft.hasChanges {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Back", systemImage: "chevron.backward") { requestDismissal() }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("back-expense-button")
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                saveButton
                    .accessibilityIdentifier("save-expense-changes-button")
            }
        }
        .alert("Update Recurring Rule?", isPresented: $showingRecurringRuleConfirmation) {
            Button("Update Expense Only") {
                saveItem(updateRecurringRule: false)
            }
            .accessibilityIdentifier("save-expense-only-button")
            Button("Update Expense and Rule") {
                saveItem(updateRecurringRule: true)
            }
            .accessibilityIdentifier("save-expense-and-rule-button")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Future expenses will use these details. The schedule and other existing expenses will stay unchanged.")
        }
        .errorAlert("Could not save expense", message: $saveErrorMessage)
        .confirmationDialog("Discard changes?", isPresented: $showDiscardConfirmation, titleVisibility: .visible) {
            Button("Discard Changes", role: .destructive) {
                close(to: destinationAfterDiscard)
            }
            .accessibilityIdentifier("discard-expense-changes-button")
            Button("Keep Editing", role: .cancel) {}
                .accessibilityIdentifier("keep-editing-expense-changes-button")
        } message: {
            Text("Your unsaved expense changes will be lost.")
        }
        .sheet(item: $split, onDismiss: finishSplit) { split in
            SplitExpenseSheet(draft: split, requestedDestination: $destinationDuringSplit,
                              onLeave: { destinationAfterSplit = $0 }, save: saveSplit)
        }
        .onChange(of: appRouter.pendingNavigation, initial: true) { _, destination in
            guard let destination else { return }
            if case .pushed(let tab) = presentation, destination.tab != tab { return }
            appRouter.pendingNavigation = nil
            if split == nil { requestDismissal(to: destination) } else { destinationDuringSplit = destination }
        }
    }

    private var saveButton: some View {
        #if os(macOS)
        Button("Save") { saveItem() }
        #else
        Button { saveItem() } label: {
            Text("Save")
                .foregroundStyle(Color.sageTint.legibleForeground(in: environment))
        }
        .buttonStyle(.borderedProminent)
        .tint(.sageTint)
        #endif
    }

    private func requestDismissal(to destination: AppRouter.Destination? = nil) {
        if draft.hasChanges {
            destinationAfterDiscard = destination
            showDiscardConfirmation = true
        } else {
            close(to: destination)
        }
    }

    private func close(to destination: AppRouter.Destination?) {
        if let destination {
            appRouter.finishNavigation(to: destination)
        } else {
            dismiss()
        }
    }

    /// Splitting needs a form without unsaved changes, so replacing the draft loses nothing.
    private func startSplit() {
        do {
            guard try modelContext.stillContains(expense) else { throw ExpenseStore.WriteError.expenseNotFound }
            draft = ExpenseEntryDraft(expense: expense)
            split = SplitDraft(expenseName: expense.name, amount: expense.amount, date: expense.date,
                               currencyCode: config.ledgerCurrencyCode)
        } catch {
            saveErrorMessage = ExpenseEntryDraft.saveErrorMessage(for: error)
        }
    }

    private func saveSplit(_ split: SplitDraft) throws -> SharedSplit {
        guard try modelContext.stillContains(expense) else { throw ExpenseStore.WriteError.expenseNotFound }
        let shared = try ExpenseStore(modelContainer: modelContext.container).saveSplit(split, ofExpenseWithID: expense.id)
        draft = ExpenseEntryDraft(expense: expense)
        return shared
    }

    private func finishSplit() {
        guard let destination = destinationAfterSplit else { return }
        destinationAfterSplit = nil
        close(to: destination)
    }

    private func saveItem(updateRecurringRule: Bool? = nil) {
        do {
            guard try modelContext.stillContains(expense) else { throw ExpenseStore.WriteError.expenseNotFound }
            try draft.validate(currencyCode: config.ledgerCurrencyCode, preserving: expense.amount)
            if updateRecurringRule == nil, try RecurringExpenseService(modelContext: modelContext).rule(for: expense) != nil {
                showingRecurringRuleConfirmation = true
                return
            }
            let updatingRule = updateRecurringRule == true
            try ExpenseStore(modelContainer: modelContext.container)
                .saveEdits(draft, to: expense, updatingRule: updatingRule, currencyCode: config.ledgerCurrencyCode)
            dismiss()
            appRouter.showToast(SageToast(
                message: updatingRule ? "Expense and recurring rule updated" : "Expense updated",
                kind: .success
            ))
        } catch {
            saveErrorMessage = ExpenseEntryDraft.saveErrorMessage(for: error)
        }
    }
}

#Preview {
    @Previewable @State var fixture = {
        let container = try! SageModelContainer.make(for: .previewEmpty)
        let expense = Expense(
            name: "Car Insurance", amount: 123.43, category: .needs,
            tag: .billsAndUtils, note: "Progressive Insurance"
        )
        container.mainContext.insert(expense)
        try! container.mainContext.save()
        return (container: container, expense: expense)
    }()

    NavigationStack {
        EditExpenseView(expense: fixture.expense, presentation: .pushed(.expenses))
    }
    .environmentInjection(container: fixture.container)
}
