import SwiftUI

extension FormStyle where Self == CardFormStyle {
    static var cards: CardFormStyle { CardFormStyle() }
}

/// Sections as the white cards the dashboard uses. The system's grouped form ignores custom row backgrounds.
struct CardFormStyle: FormStyle {
    private let rowPadding = EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14)

    func makeBody(configuration: Configuration) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                ForEach(sections: configuration.content) { section in
                    VStack(alignment: .leading, spacing: 8) {
                        section.header
                            .font(.headline)
                            .padding(.horizontal, rowPadding.leading)
                        card(section.content)
                        section.footer
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, rowPadding.leading)
                    }
                }
            }
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
            .padding(20)
        }
        .buttonStyle(CardRowButtonStyle())
        .textFieldStyle(.plain)
        .toggleStyle(CardRowToggleStyle())
        .labeledContentStyle(CardRowLabeledContentStyle())
    }

    private func card(_ rows: SubviewsCollection) -> some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                row
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(rowPadding)
                if row.id != rows.last?.id {
                    Divider().padding(.leading, rowPadding.leading)
                }
            }
        }
        .background(Color.cardBackground, in: .rect(cornerRadius: 16))
    }
}

private struct CardRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct CardRowToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer()
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .labelsHidden()
                .toggleStyle(.switch)
        }
    }
}

private struct CardRowLabeledContentStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer()
            configuration.content
        }
    }
}
