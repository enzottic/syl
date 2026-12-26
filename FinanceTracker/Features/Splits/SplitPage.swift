import SageKit
import SwiftUI

struct SplitPage: View {
    nonisolated enum Field: Hashable { case newPerson, amount(SplitDraft.Person.ID) }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var draft: SplitDraft
    /// Says what saving will do. A problem with the split takes its place.
    let outcome: LocalizedStringKey
    /// Clear this before changing steps, or the sheet keeps the focused field in view.
    var focus: FocusState<Field?>.Binding

    @ScaledMetric(relativeTo: .largeTitle) private var totalFontSize = 44

    var body: some View {
        VStack(spacing: 18) {
            header
            Picker("Split", selection: $draft.mode) {
                Text("Equally").tag(SplitDraft.Mode.equally)
                Text("Custom").tag(SplitDraft.Mode.custom)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.large)
            .accessibilityIdentifier("split-mode-picker")

            VStack(spacing: 0) {
                payerRow
                ForEach($draft.people) { $person in
                    Divider()
                    personRow($person)
                }
                Divider()
                newPersonRow
            }
            .font(DashboardCardStyle.row)
            .background(.cardBackground, in: .rect(cornerRadius: DashboardCardStyle.cornerRadius))

            message
        }
        .textFieldStyle(.plain)
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text("Split with others")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(draft.currencyString(draft.total))
                .font(.system(size: totalFontSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.3)
            Text(draft.expenseName)
                .font(.subheadline)
                .foregroundStyle(DashboardCardStyle.secondary)
        }
        .multilineTextAlignment(.center)
    }

    private var payerRow: some View {
        HStack(spacing: 12) {
            initial("Y")
            fields {
                Text("You").frame(maxWidth: .infinity, alignment: .leading)
                Text(draft.currencyString(draft.payerShare))
                    .monospacedDigit()
                    .accessibilityIdentifier("split-payer-share")
            }
            Color.clear.frame(width: 44, height: 44)
        }
        .rowPadding()
        .accessibilityElement(children: .combine)
    }

    private func personRow(_ person: Binding<SplitDraft.Person>) -> some View {
        let name = person.wrappedValue.name
        return HStack(spacing: 12) {
            initial(name.prefix(1).uppercased())
            fields {
                Text(name).frame(maxWidth: .infinity, alignment: .leading)
                switch draft.mode {
                case .equally:
                    Text(draft.currencyString(draft.share(of: person.wrappedValue)))
                        .monospacedDigit()
                case .custom:
                    SplitAmountField(name: name, text: person.amountText, placeholder: draft.text(for: 0),
                                     symbol: draft.currencySymbol, focus: focus, field: .amount(person.wrappedValue.id))
                }
            }
            .accessibilityElement(children: draft.mode == .equally ? .combine : .contain)
            Button("Remove \(name)", systemImage: "xmark") { draft.removePerson(person.wrappedValue.id) }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(DashboardCardStyle.secondary)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
                .accessibilityIdentifier("split-remove-\(name)")
        }
        .rowPadding()
    }

    private var newPersonRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus")
                .foregroundStyle(Color.sageTint)
                .frame(width: DashboardCardStyle.tileSize)
                .accessibilityHidden(true)
            TextField("Add person", text: $draft.newPersonName)
                .font(.body)
                .focused(focus, equals: .newPerson)
                .submitLabel(.done)
                .onSubmit(addPerson)
                .frame(minHeight: 44)
                .accessibilityIdentifier("split-person-field")
            Button("Add", action: addPerson)
                .buttonStyle(.plain)
                .foregroundStyle(Color.sageTint)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
                .accessibilityLabel("Add person")
                .accessibilityIdentifier("split-add-person-button")
        }
        .rowPadding()
    }

    private var message: some View {
        let problem = draft.problem
        return (problem.map { Text($0) } ?? Text(outcome))
            .font(.subheadline)
            .foregroundStyle(problem == nil ? DashboardCardStyle.secondary : DashboardCardStyle.warning)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("split-message")
    }

    private func initial(_ letter: String) -> some View {
        Text(letter)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(Color.sageTint)
            .frame(width: DashboardCardStyle.tileSize, height: DashboardCardStyle.tileSize)
            .background(Color.sage.opacity(0.25), in: .circle)
            .accessibilityHidden(true)
    }

    /// Changing layouts keeps the amount field focused, unlike switching between two views.
    private func fields(@ViewBuilder content: () -> some View) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout { content() }
    }

    private func addPerson() {
        guard !draft.newPersonName.isEmpty else { return }
        draft.addPerson()
        focus.wrappedValue = .newPerson
    }
}

private struct SplitAmountField: View {
    let name: String
    @Binding var text: String
    let placeholder: String
    let symbol: (text: String, isLeading: Bool)
    var focus: FocusState<SplitPage.Field?>.Binding
    let field: SplitPage.Field

    @State private var selection: TextSelection?

    private var isFocused: Bool { focus.wrappedValue == field }

    var body: some View {
        HStack(spacing: 2) {
            if symbol.isLeading { symbolText }
            TextField("", text: $text, selection: $selection, prompt: Text(verbatim: placeholder))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .focused(focus, equals: field)
                .accessibilityLabel("\(name) owes")
                .accessibilityIdentifier("split-amount-\(name)")
                .frame(minWidth: 56)
                .fixedSize()
                .frame(minHeight: 44)
            if !symbol.isLeading { symbolText }
        }
        .padding(.horizontal, 12)
        .background(.sageBackground, in: .rect(cornerRadius: 12))
        .task(id: isFocused) {
            // The tap places the insertion point after focus arrives, so select once it has.
            guard isFocused, (try? await Task.sleep(for: .milliseconds(50))) != nil, !text.isEmpty else { return }
            selection = TextSelection(range: text.startIndex..<text.endIndex)
        }
    }

    private var symbolText: some View {
        Text(symbol.text)
            .fixedSize()
            .accessibilityHidden(true)
    }
}

private extension View {
    func rowPadding() -> some View {
        padding(.leading, 16)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
    }
}

#Preview {
    @Previewable @FocusState var focus: SplitPage.Field?
    @Previewable @State var draft = {
        var draft = SplitDraft(expenseName: "Taco night", amount: 90, date: .now, currencyCode: "USD")!
        for name in ["Sam", "Alex"] {
            draft.newPersonName = name
            draft.addPerson()
        }
        return draft
    }()
    SplitPage(draft: $draft, outcome: "Your expense changes from $90.00 to $30.00.", focus: $focus)
        .padding()
        .background(.sageBackground)
}
