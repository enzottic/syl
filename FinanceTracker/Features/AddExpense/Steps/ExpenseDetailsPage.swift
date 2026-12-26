import SwiftUI
import SageKit

struct ExpenseDetailsPage: View {
    let allTags: [ExpenseTag]
    @Binding var tags: [ExpenseTag]
    @Binding var note: String
    var isNoteFocused: FocusState<Bool>.Binding
    let aiSuggestedTagID: UUID?
    /// Nil when the expense can't be split.
    let onSplit: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Details")
                .font(.headline)
                .padding(.horizontal, 10)

            TagPicker(tags: allTags, selectedTags: $tags, aiSuggestedTagID: aiSuggestedTagID) {
                isNoteFocused.wrappedValue = false
            }
            .padding(.horizontal, 10)

            VStack(alignment: .leading, spacing: 8) {
                Label("Note (optional)", systemImage: "text.alignleft")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)

                TextField("Add a note", text: $note, axis: .vertical)
                    .font(.body)
                    .textFieldStyle(.plain)
                    .textInputAutocapitalization(.sentences)
                    .lineLimit(3...5)
                    .focused(isNoteFocused)
                    .accessibilityLabel("Note")
                    .accessibilityHint("Optional")
                    .accessibilityIdentifier("expense-note-field")
            }
            .padding(16)
            .background(.cardBackground, in: .rect(cornerRadius: 16))

            if let onSplit {
                SplitRowButton(action: onSplit)
                    .padding(16)
                    .background(.cardBackground, in: .rect(cornerRadius: 16))
            }
        }
        .sensoryFeedback(.selection, trigger: tags.map(\.id))
    }
}
