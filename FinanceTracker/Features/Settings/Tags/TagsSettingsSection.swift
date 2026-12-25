import SwiftUI
import SwiftData
import SageKit

struct TagsSettingsSection: View {
    @Query(sort: \ExpenseTag.name) private var expenseTags: [ExpenseTag]
    @Query private var monthlyExpenses: [Expense]
    @Environment(\.modelContext) private var modelContext
    @Environment(AppConfiguration.self) private var config
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showAddTagSheet = false
    @State private var tagToEdit: ExpenseTag? = nil
    @State private var tagPendingDelete: ExpenseTag? = nil
    @State private var deleteErrorMessage: String?
    @State private var deletingTagIDs: Set<PersistentIdentifier> = []
    @State private var tagPendingHide: ExpenseTag?
    @State private var visibilityErrorMessage: String?

    init(month: Date = .now) {
        _monthlyExpenses = Query(ExpenseFetchDescriptors.month(month))
    }

    private func budgetProgress(spent: Double, budget: Double, color: Color) -> some View {
        let status = BudgetStatus(spent: spent, budget: budget)
        let currency = config.ledgerCurrencyCode
        return VStack(alignment: .leading, spacing: 4) {
            ProgressView(value: min(max(spent / budget, 0), 1))
                .tint(status.isOverBudget ? .red : color)
                .accessibilityHidden(true)

            HStack(spacing: 4) {
                Text("\(spent.currencyString(code: currency)) of \(budget.currencyString(code: currency))")
                Spacer()
                if case .overBudget(let excess) = status {
                    Text("Over by \(excess.currencyString(code: currency))")
                } else if case .underBudget(let remaining) = status {
                    Text("\(remaining.currencyString(code: currency)) left")
                }
            }
            .font(.caption2)
            .foregroundStyle(status.isOverBudget ? .red : .secondary)
        }
    }

    private func isAvailable(_ mode: SmartTaggingMode) -> Bool {
        mode == .ai || mode == .both ? TagSuggestionService.isAIAvailable : true
    }

    /// Another device may have chosen a mode that this one can't run.
    private var taggingModes: [SmartTaggingMode] {
        SmartTaggingMode.allCases.filter { isAvailable($0) || $0 == config.smartTaggingMode }
    }

    var body: some View {
        @Bindable var config = config
        let tags = expenseTags.filter { !deletingTagIDs.contains($0.persistentModelID) && !$0.isDeleted }
        let hidden = tags.filter(\.isHiddenFromExpenseEntry)
        let totals = tags.contains(where: \.hasBudget) ? TagSpending.totals(in: monthlyExpenses) : [:]
        SageList {
            Section {
                Picker("Smart Tagging Mode", selection: $config.smartTaggingMode) {
                    ForEach(taggingModes, id: \.self) { mode in
                        Text(isAvailable(mode) ? mode.rawValue : "\(mode.rawValue) (Unavailable)")
                    }
                }
                .pickerStyle(.menu)
            } header: {
                Text("Smart Tagging")
            } footer: {
                VStack(alignment: .leading) {
                    Text("Automatically suggests tags when creating a new expense.")
                    if !isAvailable(config.smartTaggingMode) {
                        Text("AI tagging was chosen on another device, but Apple Intelligence isn't available on this one.")
                    }
                    if TagSuggestionService.isAIAvailable {
                        Text("AI mode uses an on-device AI model to determine a tag. History + AI starts by searching for a matching expense, then uses AI if no match is found.")
                    }
                }
            }

            Section("Tags") {
                ForEach(tags.filter { !$0.isHiddenFromExpenseEntry }) { tag in
                    tagRow(for: tag, spent: totals[tag.id]?.amount ?? 0)
                }
            }

            if !hidden.isEmpty {
                Section("Hidden Tags") {
                    ForEach(hidden) { tag in
                        tagRow(for: tag, spent: totals[tag.id]?.amount ?? 0)
                    }
                }
            }
        }
        .transaction(value: deletingTagIDs) { transaction in
            // Alert dismissal can replace the button's animation transaction before the list updates.
            transaction.disablesAnimations = reduceMotion
            transaction.animation = reduceMotion ? nil : .default
        }
        .gradientBackground()
        .navigationTitle("Tags")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showAddTagSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add new tag")
            }
        }
        .sheet(isPresented: $showAddTagSheet) {
            TagEditorSheet()
                .presentationBackground(.sageBackground)
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $tagToEdit) { tag in
            TagEditorSheet(tagToEdit: tag)
                .presentationBackground(.sageBackground)
                .presentationDetents([.large])
        }
        .alert("Remove Tag from Expenses?", isPresented: $tagPendingDelete.isPresent(), presenting: tagPendingDelete) { tag in
            Button("Delete Tag", role: .destructive) {
                tagPendingDelete = nil
                deleteTag(tag)
            }
            Button("Cancel", role: .cancel) {}
        } message: { tag in
            let count = tag.taggedExpenses?.count ?? 0
            Text("\(count) expenses have the \(tag.name) tag. Deleting it will remove the tag from those expenses.")
        }
        .alert("Hide Tag?", isPresented: $tagPendingHide.isPresent(), presenting: tagPendingHide) { tag in
            Button("Hide Tag") { setHidden(true, for: tag) }
            Button("Cancel", role: .cancel) {}
        } message: { tag in
            Text("\(tag.name) will still appear on existing expenses, but will be hidden from the expense creator. You can show it again in tag settings.")
        }
        .errorAlert("Could not update tag", message: $visibilityErrorMessage)
        .errorAlert("Could not delete tag", message: $deleteErrorMessage)
    }

    private func tagRow(for tag: ExpenseTag, spent: Double) -> some View {
        Button {
            tagToEdit = tag
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(tag.color)
                            .frame(width: 35, height: 35)
                        TagGlyphView(tag: tag)
                            .font(.system(size: 18))
                            .foregroundStyle(.white)
                    }
                    Text(tag.name)
                        .foregroundStyle(.primary)
                    Spacer()
                    if tag.isHiddenFromExpenseEntry {
                        Label("Hidden", systemImage: "eye.slash")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let budget = tag.budget, budget > 0 {
                    budgetProgress(spent: spent, budget: budget, color: tag.color)
                }
            }
        }
        .tint(.primary)
        .contextMenu {
            visibilityButton(for: tag)
            Button("Delete", systemImage: "trash", role: .destructive) { requestDeletion(of: tag) }
        }
        .swipeActions {
            // A destructive swipe would hide the row before the user confirms deletion.
            Button("Delete") { requestDeletion(of: tag) }
                .tint(.red)
            visibilityButton(for: tag)
                .tint(.indigo)
        }
        .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
    }

    private func requestDeletion(of tag: ExpenseTag) {
        if (tag.taggedExpenses ?? []).isEmpty {
            deleteTag(tag)
        } else {
            tagPendingDelete = tag
        }
    }

    private func deleteTag(_ tag: ExpenseTag) {
        let tagID = tag.persistentModelID
        _ = deletingTagIDs.insert(tagID)
        modelContext.delete(tag)
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            _ = deletingTagIDs.remove(tagID)
            deleteErrorMessage = "Syl could not delete this tag. Please try again."
        }
    }

    private func visibilityButton(for tag: ExpenseTag) -> some View {
        Button(tag.isHiddenFromExpenseEntry ? "Show" : "Hide",
               systemImage: tag.isHiddenFromExpenseEntry ? "eye" : "eye.slash") {
            if tag.isHiddenFromExpenseEntry {
                setHidden(false, for: tag)
            } else {
                tagPendingHide = tag
            }
        }
    }

    private func setHidden(_ hidden: Bool, for tag: ExpenseTag) {
        let previousValue = tag.isHiddenFromExpenseEntry
        tag.isHiddenFromExpenseEntry = hidden
        do {
            try modelContext.save()
        } catch {
            tag.isHiddenFromExpenseEntry = previousValue
            visibilityErrorMessage = "The tag's visibility could not be saved. Please try again."
        }
    }
}

#Preview {
    @Previewable @State var config = AppConfiguration.preview
    TagsSettingsSection()
        .environment(config)
        .modelContainer(SageModelContainer.preview)
}
