import SwiftUI
import SwiftData
import SageKit

struct EditExpenseView: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.dismiss) var dismiss
    @Environment(\.modelContext) var modelContext
    @Environment(AppRouter.self) private var appRouter
    
    let expense: Expense
    let tab: SageTab
    
    @State private var draft: ExpenseEntryDraft
    @State private var saveErrorMessage: String?
    @State private var showingRecurringRuleConfirmation = false
    @State private var showDiscardConfirmation = false
    @State private var destinationAfterDiscard: AppRouter.Destination?

    init(expense: Expense, tab: SageTab) {
        self.expense = expense
        self.tab = tab
        _draft = State(initialValue: ExpenseEntryDraft(expense: expense))
    }
    
    var body: some View {
        ScrollView {
            ExpenseInfoForm(draft: $draft)
                .padding(.top, 20)
                .padding(.bottom, 40)
        }
        .background(.sageBackground)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Edit Expense")
        .navigationBarTitleDisplayMode(.inline)
        // Hiding the system back button also disables swipe-back.
        .navigationBarBackButtonHidden(draft.hasChanges)
        .toolbar {
            if draft.hasChanges {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Back") {
                        destinationAfterDiscard = nil
                        showDiscardConfirmation = true
                    }
                    .accessibilityIdentifier("back-expense-button")
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { saveItem() }
                    .accessibilityIdentifier("save-expense-changes-button")
                    .tint(.sageTint)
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
                if let destinationAfterDiscard {
                    appRouter.finishNavigation(to: destinationAfterDiscard)
                } else {
                    dismiss()
                }
            }
            .accessibilityIdentifier("discard-expense-changes-button")
            Button("Keep Editing", role: .cancel) {}
                .accessibilityIdentifier("keep-editing-expense-changes-button")
        } message: {
            Text("Your unsaved expense changes will be lost.")
        }
        .onChange(of: appRouter.pendingNavigation, initial: true) { _, destination in
            guard let destination, destination.tab == tab else { return }
            appRouter.pendingNavigation = nil
            if draft.hasChanges {
                destinationAfterDiscard = destination
                showDiscardConfirmation = true
            } else {
                appRouter.finishNavigation(to: destination)
            }
        }
        .gradientBackground()
    }

    private func saveItem(updateRecurringRule: Bool? = nil) {
        let currencyCode = config.ledgerCurrencyCode
        let amount: Double
        let recurringRule: RecurringExpenseRule?
        do {
            amount = try draft.validate(currencyCode: currencyCode, preserving: expense.amount)
            recurringRule = updateRecurringRule == false ? nil
                : try RecurringExpenseService(modelContext: modelContext).rule(for: expense)
        } catch {
            saveErrorMessage = error.localizedDescription
            return
        }

        if updateRecurringRule == nil, recurringRule != nil {
            showingRecurringRuleConfirmation = true
            return
        }

        if updateRecurringRule == true && recurringRule == nil {
            saveErrorMessage = "The recurring rule no longer exists. Save again to update just this expense."
            return
        }
        if let recurringRule, amount != recurringRule.amount,
           !MonetaryAmount.isValid(amount, currencyCode: currencyCode, requiresPositive: true) {
            saveErrorMessage = MonetaryAmount.validationMessage(currencyCode: currencyCode, requiresPositive: true)
            return
        }

        let trimmedName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        expense.name = trimmedName
        expense.amount = amount
        expense.date = draft.date
        expense.category = draft.category
        expense.tags = draft.tags
        expense.note = draft.note
        expense.markUserEdited()
        
        if let rule = recurringRule {
            rule.name = trimmedName
            rule.amount = amount
            rule.category = draft.category
            rule.tags = draft.tags
            rule.note = draft.note
        }
        do {
            try modelContext.save()
            dismiss()
            appRouter.showToast(SageToast(
                message: recurringRule == nil ? "Expense updated" : "Expense and recurring rule updated",
                kind: .success
            ))
        } catch {
            modelContext.rollback()
            saveErrorMessage = "Syl could not save this expense. Check available storage and try again."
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
        EditExpenseView(expense: fixture.expense, tab: .expenses)
    }
    .environmentInjection(container: fixture.container)
}
