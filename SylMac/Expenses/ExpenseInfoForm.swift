import SageKit
import SwiftData
import SwiftUI

/// The Mac's counterpart to the iOS form of the same name: typed amounts, no keypad or keyboard toolbar.
struct ExpenseInfoForm: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ExpenseTag.name) private var expenseTags: [ExpenseTag]

    @Binding var draft: ExpenseEntryDraft
    var isNewExpense = false
    var onSplit: (() -> Void)?

    @State private var amountText = ""
    @State private var pastExpenses: [Expense] = []
    @State private var suggestionName: String?
    @State private var aiSuggestedTagID: UUID?
    @FocusState private var focusedField: Field?

    private enum Field { case name, amount, note }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $draft.name, prompt: Text("What was it for?"))
                    .focused($focusedField, equals: .name)
                    .accessibilityIdentifier("expense-name-field")
                if isNewExpense, focusedField == .name, draft.amount == nil {
                    ForEach(pastExpenses) { expense in
                        Button { draft.apply(expense) } label: { suggestionRow(expense) }
                            .buttonStyle(.plain)
                    }
                }
                TextField("Amount (\(config.ledgerCurrencyCode))", text: $amountText, prompt: Text(verbatim: "0.00"))
                    .monospacedDigit()
                    .focused($focusedField, equals: .amount)
                    .help("Enter a negative amount for a refund")
                    .accessibilityIdentifier("expense-amount-field")
                if isAmountInvalid {
                    Text(MonetaryAmount.validationMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                Picker("Category", selection: $draft.category) {
                    ForEach(ExpenseCategory.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                DatePicker("Date", selection: $draft.date, displayedComponents: .date)
            }

            Section {
                TagPicker(tags: expenseTags, selectedTags: $draft.tags, aiSuggestedTagID: aiSuggestedTagID)
            }

            Section {
                TextField("Note", text: $draft.note, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...4)
                    .focused($focusedField, equals: .note)
                    .accessibilityIdentifier("expense-note-field")
            }

            if let onSplit, draft.canSplit(currencyCode: config.ledgerCurrencyCode) {
                Section {
                    LabeledContent {
                        Button("Split…", action: onSplit)
                            .disabled(draft.hasChanges)
                            .accessibilityLabel("Split with others")
                            .accessibilityIdentifier("split-expense-button")
                    } label: {
                        Text("Split with others")
                        if draft.hasChanges { Text("Save your changes first") }
                    }
                }
            }

            if isNewExpense {
                Section {
                    Toggle("Repeat", isOn: $draft.isRecurring)
                        .disabled(isRefund)
                        .help(isRefund ? "Refunds can’t repeat" : "")
                    if draft.isRecurring {
                        Picker("Frequency", selection: $draft.recurrenceFrequency) {
                            ForEach(RecurrenceFrequency.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        // The edit screens supply their own scroll view.
        .scrollDisabled(!isNewExpense)
        .fixedSize(horizontal: false, vertical: !isNewExpense)
        .onChange(of: expenseTags.map(\.id), initial: true) { draft.dropDeletedTags(keeping: expenseTags) }
        .onAppear { if isNewExpense { focusedField = .name } }
        .onChange(of: draft.amount, initial: true) { _, amount in
            if amount != AmountInput.parse(amountText) { amountText = amount.map { AmountInput.text(for: $0) } ?? "" }
            if isNewExpense, isRefund { draft.isRecurring = false }
        }
        .onChange(of: amountText) { _, text in
            let amount = AmountInput.parse(text)
            if draft.amount != amount { draft.amount = amount }
        }
        .onChange(of: focusedField) { previous, _ in
            if previous == .name { suggestionName = draft.name }
        }
        .onChange(of: draft.tags) { _, tags in
            if !tags.contains(where: { $0.id == aiSuggestedTagID }) { aiSuggestedTagID = nil }
        }
        .task(id: draft.name) {
            guard isNewExpense, (try? await Task.sleep(for: .milliseconds(200))) != nil else { return }
            let matches = try? ExpenseSuggestionHistory.recentDistinctMatches(for: draft.name, limit: 3, in: modelContext)
            pastExpenses = matches ?? []
        }
        .task(id: suggestionName) {
            guard let name = suggestionName, draft.acceptsTagSuggestion,
                  let suggestion = await TagSuggestionService().suggestTag(
                    forExpenseNamed: name, tags: expenseTags, in: modelContext, mode: config.smartTaggingMode
                  ), !Task.isCancelled, draft.name == name, draft.acceptsTagSuggestion else { return }
            draft.applySuggestedTag(suggestion.tag)
            aiSuggestedTagID = suggestion.source == .ai ? suggestion.tag.id : nil
        }
    }

    private var isRefund: Bool { (draft.amount ?? 0) < 0 }

    private var isAmountInvalid: Bool {
        guard let amount = draft.amount else { return !["", "-"].contains(amountText) }
        return amount != 0 && !MonetaryAmount.isValid(amount, currencyCode: config.ledgerCurrencyCode)
    }

    private func suggestionRow(_ expense: Expense) -> some View {
        HStack {
            Label(expense.name, systemImage: "clock")
            Spacer()
            Text(expense.amount.currencyString(code: config.ledgerCurrencyCode))
                .monospacedDigit()
        }
        .foregroundStyle(.secondary)
        .contentShape(.rect)
    }
}

#Preview {
    @Previewable @State var draft = ExpenseEntryDraft(expense: .example)
    ExpenseInfoForm(draft: $draft, isNewExpense: true)
        .environmentInjection()
}
