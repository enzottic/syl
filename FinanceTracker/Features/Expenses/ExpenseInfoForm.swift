import SwiftUI
import SwiftData
import SageKit

struct ExpenseInfoForm: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.modelContext) private var modelContext
    @Environment(\.categoryColors) private var categoryColors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \ExpenseTag.name) private var expenseTags: [ExpenseTag]
    @Binding var draft: ExpenseEntryDraft
    var onSplit: (() -> Void)?
    @FocusState private var focusedField: Field?
    @State private var suggestionName: String?
    @State private var aiSuggestedTagID: UUID?
    @State private var showDatePicker = false

    private enum Field: Hashable { case name, amount, note }

    var body: some View {
        VStack(spacing: 16) {
            CentsFirstCurrencyField(amount: $draft.amount, focus: $focusedField, focusValue: .amount, layout: .header)
                .padding(.horizontal)
            detailsCard
            VStack(alignment: .leading, spacing: 10) {
                Text("Category")
                    .font(.headline)
                    .fontWeight(.semibold)
                    .foregroundStyle(DashboardCardStyle.label)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal)
                ExpenseCategoryTiles(category: $draft.category, onInteraction: dismissKeyboard)
                    .padding(.horizontal)
            }
            tagPicker.padding(.horizontal)
        }
        .onChange(of: expenseTags.map(\.id), initial: true) { draft.dropDeletedTags(keeping: expenseTags) }
        .onChange(of: draft.tags) { _, newValue in
            if !newValue.contains(where: { $0.id == aiSuggestedTagID }) { aiSuggestedTagID = nil }
        }
        .sensoryFeedback(.selection, trigger: draft.category)
        .sensoryFeedback(.selection, trigger: draft.tags.map(\.id))
        .onChange(of: focusedField) { old, current in
            if current == .name { suggestionName = nil }
            if old == .name { suggestionName = draft.name }
        }
        .task(id: suggestionName) {
            guard let name = suggestionName, draft.acceptsTagSuggestion,
                  let suggestion = await TagSuggestionService().suggestTag(
                    forExpenseNamed: name, tags: expenseTags, in: modelContext, mode: config.smartTaggingMode
                  ), !Task.isCancelled, draft.name == name, draft.acceptsTagSuggestion else { return }
            draft.applySuggestedTag(suggestion.tag)
            aiSuggestedTagID = suggestion.source == .ai ? suggestion.tag.id : nil
        }
        .toolbar {
            // Otherwise it also covers the keyboard in sheets opened from this form.
            if focusedField != nil {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(focusedField == .name ? "Next" : "Done") {
                        if focusedField == .name { focusedField = .amount } else { dismissKeyboard() }
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("expense-keyboard-continue-button")
                }
            }
        }
    }

    private var tagPicker: some View {
        TagPicker(
            tags: expenseTags, selectedTags: $draft.tags,
            aiSuggestedTagID: aiSuggestedTagID, onInteraction: dismissKeyboard
        )
    }

    private var nameField: some View {
        TextField("What was it for?", text: $draft.name)
            .accessibilityIdentifier("expense-name-field")
            .accessibilityLabel("Expense name")
            .font(.title3.bold())
            .submitLabel(.next)
            .focused($focusedField, equals: .name)
            .onSubmit { focusedField = .amount }
    }

    private var nameRow: some View {
        let tag = draft.tags.first { !$0.isDeleted }
        let tagColor = config.expenseColorSource == .tag ? tag?.color : nil
        return HStack(spacing: 12) {
            DashboardRowIcon(
                glyph: tag?.glyph ?? .symbol(draft.category.symbolName),
                color: tagColor ?? draft.category.color(in: categoryColors),
                prominent: true
            )
            VStack(alignment: .leading, spacing: 2) {
                Text("Name")
                    .font(.footnote)
                    .foregroundStyle(DashboardCardStyle.secondary)
                    .accessibilityHidden(true)
                nameField
            }
            Image(systemName: "pencil")
                .foregroundStyle(DashboardCardStyle.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
        .contentShape(.rect)
        .onTapGesture { focusedField = .name }
    }

    private var detailsCard: some View {
        VStack(spacing: 0) {
            nameRow
            Divider()
            Button {
                dismissKeyboard()
                withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) { showDatePicker.toggle() }
            } label: {
                HStack(spacing: 12) {
                    rowIcon("calendar")
                    Text("Date")
                        .font(.subheadline)
                        .foregroundStyle(DashboardCardStyle.secondary)
                    Spacer()
                    Text(Calendar.current.isDateInToday(draft.date) ? "Today" : draft.date.formatted(date: .abbreviated, time: .omitted))
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(showDatePicker ? 180 : 0))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("expense-date-button")
            .accessibilityLabel("Date")
            .accessibilityValue(draft.date.formatted(date: .long, time: .omitted))
            .accessibilityHint(showDatePicker ? "Closes the date picker" : "Opens the date picker")

            if showDatePicker {
                DatePicker("", selection: $draft.date, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                    .onChange(of: draft.date) {
                        withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) { showDatePicker = false }
                    }
                    .transition(.opacity.combined(with: .offset(y: -8)))
            }

            Divider().padding(.leading, 52)

            HStack(spacing: 12) {
                rowIcon("text.alignleft")
                    .accessibilityHidden(true)
                Text("Note")
                    .font(.subheadline)
                    .foregroundStyle(DashboardCardStyle.secondary)
                    .accessibilityHidden(true)
                Spacer()
                TextField("Optional", text: $draft.note, axis: .vertical)
                    .accessibilityIdentifier("expense-note-field")
                    .accessibilityLabel("Note")
                    .font(.subheadline)
                    .multilineTextAlignment(.trailing)
                    .focused($focusedField, equals: .note)
                    .lineLimit(1...4)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(.rect)
            .onTapGesture { focusedField = .note }

            if let onSplit, draft.canSplit(currencyCode: config.ledgerCurrencyCode) {
                Divider().padding(.leading, 52)
                splitRow(action: onSplit)
            }
        }
        .background(.cardBackground)
        .clipShape(.rect(cornerRadius: DashboardCardStyle.cornerRadius))
        .padding(.horizontal)
    }

    private func splitRow(action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Button {
                dismissKeyboard()
                action()
            } label: {
                HStack(spacing: 12) {
                    rowIcon("person.2")
                    Text("Split with others")
                        .font(DashboardCardStyle.row)
                        .foregroundStyle(Color.sageTint)
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DashboardCardStyle.secondary)
                }
                .contentShape(.rect.inset(by: -14))
            }
            .buttonStyle(.plain)
            .disabled(draft.hasChanges)
            .accessibilityIdentifier("split-expense-button")
            // Outside the button, so it isn't dimmed too.
            if draft.hasChanges {
                Text("Save your changes first")
                    .font(.footnote)
                    .foregroundStyle(DashboardCardStyle.secondary)
                    .padding(.leading, 36)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func rowIcon(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 17))
            .foregroundStyle(Color.sageTint)
            .frame(width: 24, alignment: .center)
    }

    private func dismissKeyboard() {
        focusedField = nil
    }
}

#Preview("Edit") {
    @Previewable @State var draft = ExpenseEntryDraft(expense: .example)

    ScrollView {
        ExpenseInfoForm(draft: $draft)
            .padding(.vertical, 20)
    }
    .environmentInjection()
}
