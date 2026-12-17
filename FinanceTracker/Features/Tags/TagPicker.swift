import SwiftUI
import SwiftData
import SageKit

struct TagPicker: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let tags: [ExpenseTag]
    @Binding var selectedTags: [ExpenseTag]
    var aiSuggestedTagID: UUID?
    var style: ExpenseFormStyle = .standard
    var onInteraction: () -> Void = {}

    @State private var newTagSheetIsPresented = false

    private func toggle(_ tag: ExpenseTag) {
        if let index = selectedTags.firstIndex(where: { $0.id == tag.id }) {
            selectedTags.remove(at: index)
        } else {
            selectedTags.append(tag)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if style == .daylight {
                HStack {
                    Text("Tags")
                        .font(.headline)
                        .foregroundStyle(DashboardCardStyle.label)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    addButton
                }
            }
            choices
        }
        .padding(.horizontal, style == .daylight ? 0 : 10)
        .padding(.vertical, style == .daylight ? 0 : 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $newTagSheetIsPresented) {
            TagEditorSheet { newTag in
                selectedTags.append(newTag)
            }
        }
    }

    private var choices: some View {
        let selectedIDs = Set(selectedTags.map(\.id))
        // A hidden tag must still be removable from an older expense.
        let visible = tags.filter { !$0.isDeleted && (!$0.isHiddenFromExpenseEntry || selectedIDs.contains($0.id)) }
        return FlowLayout(spacing: 8, alignment: .leading) {
            ForEach(visible, id: \.self) { option in
                let selected = selectedIDs.contains(option.id)
                Button {
                    onInteraction()
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.2)) {
                        toggle(option)
                    }
                } label: {
                    TagCapsule(
                        tag: option,
                        aiSuggested: selected && aiSuggestedTagID == option.id,
                        isSelected: selected,
                        style: style
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("expense-tag-\(option.id)")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityValue(selected ? "Selected" : "Not selected")
            }

            if style == .standard { addButton }
        }
    }

    private var addButton: some View {
        Button {
            onInteraction()
            newTagSheetIsPresented = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "plus")
                Text("Add")
            }
            .font(style == .daylight ? .subheadline.weight(.semibold) : .subheadline)
            .foregroundStyle(style == .daylight ? Color.sageTint : .black)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(style == .daylight ? Color.sageTint.opacity(0.1) : .sageAccent, in: .capsule)
            .frame(minHeight: style == .daylight ? 44 : nil)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add new tag")
        .accessibilityIdentifier("add-expense-tag-button")
    }
}

#Preview {
    @Previewable @State var fixture = {
        let container = try! SageModelContainer.make(for: .previewEmpty)
        let dining = ExpenseTag.dining
        let tags = [dining, ExpenseTag.groceries, ExpenseTag.shopping]
        tags.forEach { container.mainContext.insert($0) }
        try! container.mainContext.save()
        return (container: container, tags: tags, selectedTags: [dining])
    }()

    VStack(spacing: 20) {
        TagPicker(tags: fixture.tags, selectedTags: $fixture.selectedTags)
        Text("Item down here)")
    }
    .environmentInjection(container: fixture.container)
}
