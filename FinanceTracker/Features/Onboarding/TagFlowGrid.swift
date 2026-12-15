import SwiftUI
import SageKit

struct TagFlowGrid: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let tags: [ExpenseTag]
    @Binding var selectedTagNames: Set<String>

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(tags) { tag in
                tagButton(tag)
            }
        }
    }

    private func tagButton(_ tag: ExpenseTag) -> some View {
        let isSelected = selectedTagNames.contains(tag.name)
        return Button {
            if isSelected {
                selectedTagNames.remove(tag.name)
            } else {
                selectedTagNames.insert(tag.name)
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: tag.symbolName ?? "tag")
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark")
                            .fontWeight(.bold)
                    }
                }
                .foregroundStyle(.sageTint)
                .accessibilityHidden(true)
                Text(tag.name)
                    .font(.subheadline.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .background(isSelected ? Color.sage.opacity(0.14) : Color.cardBackground, in: .rect(cornerRadius: 18))
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(isSelected ? Color.sage.opacity(0.75) : Color.primary.opacity(0.12))
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("onboarding-tag-\(tag.name)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
    }
}
