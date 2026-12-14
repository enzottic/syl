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
    @FocusState private var focusedField: Field?
    @State private var suggestionName: String?
    @State private var aiSuggestedTagID: UUID?
    @State private var showDatePicker = false

    private enum Field: Hashable { case name, amount, note }

    var body: some View {
        VStack(spacing: 20) {
            entryCard
            sectionHeader(title: "Category") {
                inlineCategoryPicker
            }
            detailsCard
            sectionHeader(title: "Tags") {
                TagPicker(
                    tags: expenseTags, selectedTags: $draft.tags,
                    aiSuggestedTagID: aiSuggestedTagID, onInteraction: dismissKeyboard
                )
                .padding(.horizontal, 8)
            }
        }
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
            guard let name = suggestionName, draft.tags.isEmpty,
                  let suggestion = await TagSuggestionService().suggestTag(
                    forExpenseNamed: name, tags: expenseTags, in: modelContext, mode: config.smartTaggingMode
                  ), !Task.isCancelled, draft.name == name, draft.tags.isEmpty else { return }
            draft.tags = [suggestion.tag]
            aiSuggestedTagID = suggestion.source == .ai ? suggestion.tag.id : nil
        }
        .toolbar {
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

    private var entryCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            nameHeader
                .padding(20)
            Divider().padding(.horizontal, 20)
            CentsFirstCurrencyField(amount: $draft.amount, focus: $focusedField, focusValue: .amount)
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 20)
        }
        .background(.cardBackground, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }

    private var nameHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Name")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            TextField("What was it for?", text: $draft.name)
                .accessibilityIdentifier("expense-name-field")
                .accessibilityLabel("Expense name")
                .font(.title2.weight(.semibold))
                .submitLabel(.next)
                .focused($focusedField, equals: .name)
                .onSubmit { focusedField = .amount }
                .frame(minHeight: 44)
        }
    }

    private var detailsCard: some View {
        VStack(spacing: 0) {
            Button {
                dismissKeyboard()
                withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) { showDatePicker.toggle() }
            } label: {
                HStack(spacing: 12) {
                    rowIcon("calendar")
                    Text("Date")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(Calendar.current.isDateInToday(draft.date) ? "Today" : draft.date.formatted(date: .abbreviated, time: .omitted))
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .buttonStyle(.plain)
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
                    .foregroundStyle(.secondary)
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
        }
        .background(.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }

    private func rowIcon(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .regular))
            .foregroundStyle(.secondary)
            .frame(width: 24, alignment: .center)
    }

    private func dismissKeyboard() {
        focusedField = nil
    }

    private var inlineCategoryPicker: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                inlineCategoryButtons
            }

            VStack(spacing: 10) {
                inlineCategoryButtons
            }
        }
        .padding(.horizontal)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: draft.category)
    }

    private var inlineCategoryButtons: some View {
        ForEach(ExpenseCategory.allCases, id: \.self) { category in
            let selected = draft.category == category
            let color = category.color(in: categoryColors)
            Button {
                dismissKeyboard()
                draft.category = category
            } label: {
                HStack(spacing: 8) {
                    Circle().fill(color).frame(width: 10, height: 10)
                    Text(category.rawValue).font(.subheadline).foregroundStyle(.primary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(selected ? color.opacity(0.18) : .cardBackground, in: .rect(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(selected ? color.opacity(0.6) : .clear, lineWidth: 1.5)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("expense-category-\(category.rawValue.lowercased())")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityValue(selected ? "Selected" : "Not selected")
        }
    }

    @ViewBuilder
    private func sectionHeader<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
                .padding(.horizontal)
            content()
        }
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
