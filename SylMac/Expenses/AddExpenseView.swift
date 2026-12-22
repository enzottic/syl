import SageKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct AddExpenseView: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ExpenseTag.name) private var allTags: [ExpenseTag]

    @State private var draft: ExpenseEntryDraft
    @State private var receipt: ReceiptSource?
    @State private var showReceiptPicker = false
    @State private var showDiscardConfirmation = false
    @State private var errorMessage: String?

    init(request: ExpenseEntryRequest) {
        _draft = State(initialValue: ExpenseEntryDraft(expense: request.expense))
        _receipt = State(initialValue: request.receiptData.map(ReceiptSource.file))
    }

    var body: some View {
        ExpenseInfoForm(draft: $draft, isNewExpense: true)
            .disabled(receipt != nil)
            .overlay {
                if receipt != nil {
                    ProgressView("Reading receipt…")
                        .padding(24)
                        .background(.regularMaterial, in: .rect(cornerRadius: 12))
                }
            }
            .frame(width: 480, height: 560)
            .navigationTitle("New Expense")
            .toolbar {
                if ReceiptParser.isAvailable {
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Read Receipt…", systemImage: "doc.text.viewfinder") { showReceiptPicker = true }
                            .labelStyle(.titleAndIcon)
                            .help("Fill in the details from a photo of a receipt. You can also drop one here.")
                            .disabled(receipt != nil)
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: requestDismissal)
                        .accessibilityIdentifier("cancel-expense-button")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add Expense", action: save)
                        .disabled(receipt != nil)
                        .accessibilityIdentifier("save-expense-button")
                }
            }
            .fileImporter(isPresented: $showReceiptPicker, allowedContentTypes: [.image]) { result in
                switch result {
                case .success(let url): readReceipt(at: url)
                case .failure(let error): errorMessage = error.localizedDescription
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard ReceiptParser.isAvailable, receipt == nil, let url = urls.first else { return false }
                readReceipt(at: url)
                return true
            }
            .task(id: receipt) {
                guard let receipt else { return }
                do {
                    let parsed = try await ReceiptParser.parse(receipt, tags: allTags)
                    guard !Task.isCancelled else { return }
                    draft.apply(parsed, tags: allTags)
                } catch {
                    guard !Task.isCancelled else { return }
                    errorMessage = error.localizedDescription
                }
                self.receipt = nil
            }
            .confirmationDialog("Discard expense?", isPresented: $showDiscardConfirmation) {
                Button("Discard Expense", role: .destructive) { dismiss() }
                Button("Keep Editing", role: .cancel) {}
            } message: {
                Text("The details you've entered will be lost.")
            }
            .errorAlert("Expense", message: $errorMessage)
    }

    private func readReceipt(at url: URL) {
        do {
            receipt = .file(try ReceiptImageImport.loadData(from: url))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func requestDismissal() {
        if draft.hasChanges { showDiscardConfirmation = true } else { dismiss() }
    }

    private func save() {
        do {
            try ExpenseStore(modelContainer: modelContext.container).save(draft, currencyCode: config.ledgerCurrencyCode)
            draft.donateIntent(currencyCode: config.ledgerCurrencyCode)
            dismiss()
            router.showToast(SageToast(message: "Expense saved", kind: .success))
        } catch {
            errorMessage = ExpenseEntryDraft.saveErrorMessage(for: error)
        }
    }
}

#Preview {
    AddExpenseView(request: ExpenseEntryRequest())
        .environmentInjection()
}
