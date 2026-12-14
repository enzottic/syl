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
                        Text("Date sets the schedule’s start and repeating day. Changing it or the frequency updates future occurrences only. End date changes only limit when generation stops; extending it allows catch-up on the current schedule.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)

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
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                    .animation(reduceMotion ? nil : .default, value: hasEndDate)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { requestDismissal() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { saveChanges() }
                }
            }
            .errorAlert("Error", message: $errorMessage)
            .confirmationDialog("Update Future Schedule?", isPresented: $showScheduleConfirmation, titleVisibility: .visible) {
                Button("Update Future Schedule") { saveChanges(scheduleConfirmed: true) }
                Button("Cancel", role: .cancel) {}
            } message: {
                if draft.recurrenceFrequency == .monthly {
                    Text("Existing expenses stay unchanged. Monthly expenses resume after this month or the latest recorded month, whichever is later. A later start date is kept. No past expenses will be added.")
                } else {
                    Text("Existing expenses stay unchanged. The schedule repeats from the selected start date, beginning after today or the latest recorded expense, whichever is later. No past expenses will be added.")
                }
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
        .interactiveDismissDisabled(hasChanges)
    }

    private var hasChanges: Bool {
        draft.hasChanges || (hasEndDate ? endDate : nil) != rule.endDate
    }

    private func requestDismissal() {
        if hasChanges { showDiscardConfirmation = true } else { dismiss() }
    }

    private func saveChanges(scheduleConfirmed: Bool = false) {
        guard !hasEndDate || endDate >= draft.date else {
            errorMessage = "End date must be on or after the start date."
            return
        }

        let expenseAmount: Double
        do {
            expenseAmount = try draft.validate(currencyCode: config.ledgerCurrencyCode, preserving: rule.amount)
            if draft.date != rule.startDate || draft.recurrenceFrequency != rule.frequency {
                guard scheduleConfirmed else {
                    showScheduleConfirmation = true
                    return
                }
                let ruleID = rule.id
                let existingExpenses = try modelContext.fetch(FetchDescriptor<Expense>(
                    predicate: #Predicate { $0.recurringExpenseId == ruleID }
                ))
                try rule.editSchedule(startDate: draft.date, frequency: draft.recurrenceFrequency,
                                      endDate: hasEndDate ? endDate : nil,
                                      in: .current, after: .now, existingExpenses: existingExpenses)
            }
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        rule.name = draft.name
        rule.amount = expenseAmount
        rule.note = draft.note
        rule.category = draft.category
        rule.tags = draft.tags
        rule.endDate = hasEndDate ? endDate : nil

        do {
            try modelContext.save()
            dismiss()
        } catch {
            modelContext.rollback()
            errorMessage = "Failed to save: \(error.localizedDescription)"
        }
    }
}
