import SwiftUI
import SwiftData
import SageKit

struct TagPicker: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let tags: [ExpenseTag]
    @Binding var selectedTags: [ExpenseTag]
    var aiSuggestedTagID: UUID?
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
        let selectedIDs = Set(selectedTags.map(\.id))
        // A hidden tag must still be removable from an older expense.
        let choices = tags.filter { !$0.isDeleted && (!$0.isHiddenFromExpenseEntry || selectedIDs.contains($0.id)) }
        FlowLayout(spacing: 8, alignment: .leading) {
            ForEach(choices, id: \.self) { option in
                let selected = selectedIDs.contains(option.id)
                Button {
                    onInteraction()
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.2)) {
                        toggle(option)
                    }
                } label: {
                    TagCapsule(
                        tag: option,
                        .medium,
                        aiSuggested: selected && aiSuggestedTagID == option.id,
                        isSelected: selected
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("expense-tag-\(option.id)")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityValue(selected ? "Selected" : "Not selected")
            }

            Button {
                onInteraction()
                newTagSheetIsPresented.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "plus")
                    Text("Add")
                }
                .font(.subheadline)
                .foregroundStyle(.black)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.sageAccent))
                .accessibilityLabel(Text("Add new tag"))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("add-expense-tag-button")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $newTagSheetIsPresented) {
            TagEditorSheet { newTag in
                selectedTags.append(newTag)
            }
        }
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
