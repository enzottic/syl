import SageKit
import SwiftData
import SwiftUI

/// The Mac's counterpart to `AcceptSplitSheet`, as one form instead of steps.
struct AcceptSplitView: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.modelContext) private var modelContext
    let split: ExpenseSplit

    var body: some View {
        AcceptSplitForm(
            split: split, ledgerCurrencyCode: config.ledgerCurrencyCode,
            draft: ExpenseEntryDraft(split: split, store: ExpenseStore(modelContainer: modelContext.container))
        )
        // Start over if another device changes the currency, so an entered amount is never read in the new one.
        .id(config.ledgerCurrencyCode)
    }
}

private struct AcceptSplitForm: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ExpenseTag.name) private var allTags: [ExpenseTag]

    let split: ExpenseSplit
    let ledgerCurrencyCode: String

    @State private var draft: ExpenseEntryDraft
    @State private var share: ExpenseSplit.Share?
    @State private var amountText = ""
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

    private var ledgerAmount: Double? {
        share.flatMap { split.ledgerAmount(of: $0, ledgerCurrencyCode: ledgerCurrencyCode) }
    }

    private var needsAmount: Bool { share != nil && ledgerAmount == nil }

    private var isAmountValid: Bool {
        MonetaryAmount.isValid(draft.amount ?? 0, currencyCode: ledgerCurrencyCode, requiresPositive: true)
    }

    private var hasChanges: Bool { draft.hasChosenCategoryOrTags || (needsAmount && draft.amount != nil) }

    private var canSave: Bool { share != nil && isAmountValid && !isFinished }

    var body: some View {
        Form {
            Section {
                if split.shares.count > 1 { sharePicker }
                LabeledContent("Name") { Text(draft.name) }
                LabeledContent("Date") { Text(draft.date, format: .dateTime.year().month().day()) }
                amountRow
                Picker("Category", selection: $draft.category) {
                    ForEach(ExpenseCategory.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            } header: {
                Text(split.summary)
            } footer: {
                if needsAmount, let share {
                    Text(split.amountExplanation(for: share, ledgerCurrencyCode: ledgerCurrencyCode))
                }
            }

            Section {
                TagPicker(tags: allTags, selectedTags: $draft.tags, aiSuggestedTagID: aiSuggestedTagID)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .frame(width: 480, height: 480)
        .navigationTitle("Add your share")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", action: requestDismissal)
                    .accessibilityIdentifier("cancel-expense-button")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Add Expense", action: save)
                    .disabled(!canSave)
                    .accessibilityIdentifier("save-expense-button")
            }
        }
        .confirmationDialog("Discard expense?", isPresented: $showDiscardConfirmation) {
            Button("Discard Expense", role: .destructive) { dismiss() }
            Button("Keep Editing", role: .cancel) {}
        } message: {
            Text("The details you've entered will be lost.")
        }
        .errorAlert("Expense", message: $errorMessage)
        .onChange(of: share, initial: true) {
            amountText = ""
            draft.amount = ledgerAmount
        }
        .onChange(of: amountText) { _, text in
            if needsAmount { draft.amount = AmountInput.parse(text) }
        }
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

    private var sharePicker: some View {
        Picker("Which share is yours?", selection: $share) {
            Text("Choose").tag(ExpenseSplit.Share?.none)
            ForEach(split.shares) { share in
                Text(verbatim: "\(share.name.plainText) – \(split.currencyString(share.amount))")
                    .tag(ExpenseSplit.Share?.some(share))
            }
        }
        .accessibilityIdentifier("split-share-picker")
    }

    @ViewBuilder private var amountRow: some View {
        if needsAmount {
            TextField("Amount (\(ledgerCurrencyCode))", text: $amountText, prompt: Text(verbatim: "0.00"))
                .monospacedDigit()
                .accessibilityIdentifier("expense-amount-field")
            if !amountText.isEmpty, !isAmountValid {
                Text(MonetaryAmount.validationMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        } else if let amount = draft.amount {
            LabeledContent("Amount") {
                Text(amount.currencyString(code: ledgerCurrencyCode)).monospacedDigit()
            }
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
        router.showToast(SageToast(message: message, kind: .success))
    }
}
