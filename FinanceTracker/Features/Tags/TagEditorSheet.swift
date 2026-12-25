import SwiftUI
import SwiftData
import SageKit

struct TagEditorSheet: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.modelContext) var modelContext
    @Environment(\.dismiss) var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var tagToEdit: ExpenseTag? = nil
    var onTagAdded: ((ExpenseTag) -> Void)? = nil

    @State private var name: String = ""
    @State private var color: Color = .gray
    @State private var glyph: TagGlyph = .emoji("💰")

    @State private var hasBudget: Bool = false
    // Save can run before a formatted currency field loses focus and commits its value.
    @State private var budgetText: String = ""

    @State private var showingGlyphPicker: Bool = false
    @State private var saveErrorMessage: String?
    // Keep the last emoji for devices that can't render the selected symbol.
    @State private var fallbackEmoji: String = "💰"
    @State private var showDiscardConfirmation = false
    @State private var initialDraft: TagDraft?

    private var isEditing: Bool { tagToEdit != nil }

    private var storedGlyphFields: (emoji: String, symbolName: String?) {
        (glyph.emojiValue ?? fallbackEmoji, glyph.symbolValue)
    }
    
    private let presetColors: [(color: Color, label: LocalizedStringKey)] = [
        (.red, "Red color"), (.orange, "Orange color"), (.yellow, "Yellow color"),
        (.green, "Green color"), (.mint, "Mint color"), (.teal, "Teal color"),
        (.blue, "Blue color"), (.indigo, "Indigo color"), (.purple, "Purple color"),
        (.pink, "Pink color")
    ]
    
    private var displayName: String {
        name.isEmpty ? "Tag Name" : name
    }
    
    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (!hasBudget || parsedBudget != nil)
    }

    private var parsedBudget: Double? {
        guard hasBudget else { return nil }
        // Preserve historical precision when only other tag details change.
        if budgetText == initialDraft?.budgetText, let originalBudget = tagToEdit?.budget {
            return originalBudget
        }
        return AmountInput.parse(budgetText, currencyCode: config.ledgerCurrencyCode, requiresPositive: true)
    }

    private var budgetValidationMessage: String {
        MonetaryAmount.validationMessage + " Turn off Monthly Budget to remove the limit."
    }
    
    var body: some View {
        editorLayout
            .textFieldStyle(.plain)
            .macSheetSize(width: 420, height: 540)
            .sheet(isPresented: $showingGlyphPicker) {
                TagGlyphPickerSheet(glyph: $glyph, tint: color)
            }
            .errorAlert("Could not save tag", message: $saveErrorMessage)
            .confirmationDialog("Discard changes?", isPresented: $showDiscardConfirmation, titleVisibility: .visible) {
                Button("Discard Changes", role: .destructive) { dismiss() }
                    .accessibilityIdentifier("discard-tag-button")
                Button("Keep Editing", role: .cancel) {}
                    .accessibilityIdentifier("keep-editing-tag-button")
            } message: {
                Text("Your unsaved tag changes will be lost.")
            }
            .interactiveDismissDisabled(hasChanges)
            .onChange(of: glyph) { _, newValue in
                if case .emoji(let value) = newValue { fallbackEmoji = value }
            }
            .onAppear {
                if let tag = tagToEdit {
                    name = tag.name
                    glyph = tag.glyph
                    fallbackEmoji = tag.emoji
                    color = Color(tag.uiColor)
                    hasBudget = tag.budget != nil
                    budgetText = tag.budget.map { AmountInput.text(for: $0) } ?? ""
                }
                initialDraft = currentDraft
            }
    }

    #if os(macOS)
    private var editorLayout: some View {
        ScrollView {
            editorContent
                .padding(.top, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .toggleStyle(CardRowToggleStyle())
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", action: requestDismissal)
                    .accessibilityIdentifier("cancel-tag-button")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(isEditing ? "Save Tag" : "Add Tag", action: save)
                    .disabled(!canSave)
            }
        }
    }
    #else
    private var editorLayout: some View {
        VStack(spacing: 24) {
            HStack {
                Button("Cancel") { requestDismissal() }
                    .foregroundStyle(.primary)
                    .accessibilityIdentifier("cancel-tag-button")
                Spacer()
            }
            .padding(.horizontal)
            ScrollView {
                editorContent
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)

            Button(action: save) {
                Text(isEditing ? "Save Tag" : "Add Tag")
                    .font(.headline)
                    .foregroundStyle(canSave ? Color.black : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(.sage)
            .disabled(!canSave)
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .padding(.top)
    }
    #endif

    private var editorContent: some View {
        VStack(spacing: 24) {
            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    Button {
                        showingGlyphPicker = true
                    } label: {
                        TagGlyphView(glyph)
                            .font(.title2)
                            .foregroundStyle(color)
                            .frame(width: 48, height: 48)
                            .background(Circle().fill(color.quaternary))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Choose tag icon")
                    .accessibilityValue(glyph.symbolValue.map { TagSymbolCatalog.accessibilityName(for: $0) } ?? glyph.emojiValue ?? "")

                    TextField("Tag Name", text: $name)
                        .font(.body)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(.cardBackground))
                }

                // Leave room for the system's medium-sheet scaling while keeping 44-point targets.
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 8)], spacing: 8) {
                    ForEach(presetColors, id: \.color) { preset in
                        let isSelected = UIColor(color).isEqual(UIColor(preset.color))
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                color = preset.color
                            }
                        } label: {
                            Circle()
                                .fill(preset.color)
                                .frame(width: 28, height: 28)
                                .overlay(
                                    Circle()
                                        .stroke(Color.primary, lineWidth: isSelected ? 2.5 : 0)
                                        .padding(-2)
                                )
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(preset.label))
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                    
                    ColorPicker("Custom color", selection: $color)
                        .labelsHidden()
                        .frame(maxWidth: .infinity, minHeight: 48)
                }

                Divider()

                VStack(spacing: 10) {
                    Toggle(isOn: $hasBudget) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Monthly Budget")
                                .font(.subheadline)
                            Text("Cap how much you spend on this tag each month")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(color)

                    if hasBudget {
                        HStack(spacing: 4) {
                            Text("Limit")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Text(config.ledgerCurrencyCode)
                                .foregroundStyle(.secondary)
                            TextField("0.00", text: $budgetText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: .infinity)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(.cardBackground))
                        .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .top)))
                        if parsedBudget == nil {
                            Text(budgetValidationMessage)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }
                }
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 16).fill(.cardBackground))
            .padding(.horizontal)
            
            Text(glyph: glyph, name: displayName)
                .font(.title3)
                .fontWeight(.semibold)
                .foregroundStyle(.primary)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(Capsule().fill(color.quaternary))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: color)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: glyph)
        }
        .padding(.bottom)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: hasBudget)
    }

    private func save() {
        guard canSave else { return }
        let currencyCode = config.ledgerCurrencyCode
        let resolvedBudget = parsedBudget
        if hasBudget {
            guard let resolvedBudget,
                  resolvedBudget == tagToEdit?.budget || MonetaryAmount.isValid(resolvedBudget, currencyCode: currencyCode, requiresPositive: true) else {
                saveErrorMessage = budgetValidationMessage
                return
            }
        }
        let stored = storedGlyphFields
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if let tag = tagToEdit {
                tag.name = name
                tag.uiColor = UIColor(color)
                tag.emoji = stored.emoji
                tag.symbolName = stored.symbolName
                tag.budget = resolvedBudget
                try modelContext.save()
            } else {
                let newExpenseTag = ExpenseTag(name: name, uiColor: UIColor(color), emoji: stored.emoji, symbolName: stored.symbolName, budget: resolvedBudget)
                modelContext.insert(newExpenseTag)
                try modelContext.save()
                onTagAdded?(newExpenseTag)
            }
            dismiss()
        } catch {
            modelContext.rollback()
            saveErrorMessage = "Syl could not save this tag. Check available storage and try again."
        }
    }

    private var currentDraft: TagDraft {
        TagDraft(name: name, color: UIColor(color), glyph: glyph, hasBudget: hasBudget, budgetText: budgetText)
    }

    private var hasChanges: Bool {
        guard let initialDraft else { return false }
        return currentDraft != initialDraft
    }

    private func requestDismissal() {
        if hasChanges { showDiscardConfirmation = true } else { dismiss() }
    }
}

private struct TagDraft: Equatable {
    let name: String
    let color: UIColor
    let glyph: TagGlyph
    let hasBudget: Bool
    let budgetText: String

    static func == (lhs: TagDraft, rhs: TagDraft) -> Bool {
        lhs.name == rhs.name && lhs.color.isEqual(rhs.color) && lhs.glyph == rhs.glyph
            && lhs.hasBudget == rhs.hasBudget && lhs.budgetText == rhs.budgetText
    }
}

#Preview {
    @Previewable @State var container = try! SageModelContainer.make(for: .previewEmpty)

    TagEditorSheet()
        .modelContainer(container)
        .environment(AppConfiguration.preview)
}
