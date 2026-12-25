import SwiftUI
import SwiftData
import SageKit

struct EditRecurringRuleSheet: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let rule: RecurringExpenseRule

    @State private var draft: ExpenseEntryDraft
    @State private var hasEndDate: Bool
    @State private var endDate: Date
    @State private var showScheduleConfirmation = false

    @State private var errorMessage: String?
    @State private var showDiscardConfirmation = false

    init(rule: RecurringExpenseRule) {
        self.rule = rule
        _draft = State(initialValue: ExpenseEntryDraft(rule: rule))
        _hasEndDate = State(initialValue: rule.endDate != nil)
        _endDate = State(initialValue: rule.endDate ?? Calendar.current.date(byAdding: .month, value: 1, to: Date.now) ?? Date.now)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ExpenseInfoForm(draft: $draft)

                    Divider()
                        .padding(.horizontal)

                    VStack(spacing: 12) {
                        HStack {
                            Text("Frequency")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Picker("Frequency", selection: $draft.recurrenceFrequency) {
                                ForEach(RecurrenceFrequency.allCases, id: \.self) { freq in
                                    Text(freq.rawValue).tag(freq)
                                }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .accessibilityIdentifier("recurring-frequency-picker")
                            .tint(.primary)
                        }

                        Toggle(isOn: $hasEndDate) {
                            Text("End Date")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        if hasEndDate {
                            DatePicker(
                                "Ends on",
                                selection: $endDate,
                                in: draft.date...,
                                displayedComponents: .date
                            )
                            .font(.subheadline)
                        }
                    }
                    #if os(macOS)
                    .toggleStyle(CardRowToggleStyle())
                    .padding(.horizontal, 14)
                    #endif
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                    .animation(reduceMotion ? nil : .default, value: hasEndDate)
                }
            }
            .toolbar {
                ToolbarItem(placement: .sheetLeading) {
                    Button("Cancel") { requestDismissal() }
                }
                ToolbarItem(placement: .sheetTrailing) {
                    Button("Save") { saveChanges() }
                }
            }
            .errorAlert("Error", message: $errorMessage)
            .confirmationDialog("Update Future Schedule?", isPresented: $showScheduleConfirmation, titleVisibility: .visible) {
                Button("Update Future Schedule") { saveChanges(scheduleConfirmed: true) }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog("Discard changes?", isPresented: $showDiscardConfirmation, titleVisibility: .visible) {
                Button("Discard Changes", role: .destructive) { dismiss() }
                    .accessibilityIdentifier("discard-recurring-rule-button")
                Button("Keep Editing", role: .cancel) {}
                    .accessibilityIdentifier("keep-editing-recurring-rule-button")
            } message: {
                Text("Your unsaved recurring expense changes will be lost.")
            }
        }
        .macSheetSize(width: 480, height: 540)
        .interactiveDismissDisabled(hasChanges)
    }

    /// The picker shows only a day, so include every bill due on it.
    private var lastMoment: Date? { hasEndDate ? Calendar.current.endOfDay(for: endDate) : nil }

    private var hasChanges: Bool {
        draft.hasChanges || (hasEndDate ? endDate : nil) != rule.endDate
    }

    private func requestDismissal() {
        if hasChanges { showDiscardConfirmation = true } else { dismiss() }
    }

    private func saveChanges(scheduleConfirmed: Bool = false) {
        guard lastMoment.map({ $0 >= draft.date }) ?? true else {
            errorMessage = "End date must be on or after the start date."
            return
        }

        let expenseAmount: Double
        do {
            expenseAmount = try draft.validate(currencyCode: config.ledgerCurrencyCode, preserving: rule.amount)
            let changesSchedule = draft.date != rule.startDate || draft.recurrenceFrequency != rule.frequency
            guard !changesSchedule || scheduleConfirmed else {
                showScheduleConfirmation = true
                return
            }
            try RecurringExpenseService(modelContext: modelContext).recordDueExpenses(for: rule)
            if changesSchedule {
                let ruleID = rule.id
                let existingExpenses = try modelContext.fetch(FetchDescriptor<Expense>(
                    predicate: #Predicate { $0.recurringExpenseId == ruleID }
                ))
                try rule.editSchedule(startDate: draft.date, frequency: draft.recurrenceFrequency,
                                      endDate: lastMoment,
                                      in: .current, after: .now, existingExpenses: existingExpenses)
            }
        } catch {
            modelContext.rollback()
            errorMessage = error.localizedDescription
            return
        }

        rule.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        rule.amount = expenseAmount
        rule.note = draft.note
        rule.category = draft.category
        rule.tags = draft.tags
        rule.endDate = lastMoment

        do {
            try modelContext.save()
            dismiss()
        } catch {
            modelContext.rollback()
            errorMessage = "Failed to save: \(error.localizedDescription)"
        }
    }
}
