import SageKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct ExpenseBackupSettingsSection: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppConfiguration.self) private var config
    @Environment(AppRouter.self) private var router

    @State private var showFileImporter = false
    @State private var selectedFile: ImportFile?
    @State private var exportFormat: ExpenseDocument.Format?
    @State private var document: ExpenseDocument?
    @State private var errorMessage: String?

    var body: some View {
        SageList {
            Section {
                Button { exportFormat = .backup } label: {
                    SettingsListItem(text: "Create Syl Backup", icon: "doc.badge.arrow.up", color: .orange)
                }
                Button { exportFormat = .csv } label: {
                    SettingsListItem(text: "Export CSV", icon: "tablecells", color: .orange)
                }
            } header: {
                Text("Backup")
            } footer: {
                Text("A Syl backup preserves expenses, recurring rules, and their tags. Use CSV to open expenses in a spreadsheet.")
            }

            Section {
                Button { showFileImporter = true } label: {
                    SettingsListItem(text: "Import File", icon: "square.and.arrow.down", color: .green)
                }
            }
            if exportFormat != nil { ProgressView("Creating export") }
        }
        .disabled(exportFormat != nil || document != nil)
        .gradientBackground()
        .navigationTitle("Backup")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: exportFormat) {
            guard let exportFormat else { return }
            defer { self.exportFormat = nil }
            do {
                let file = try await ExpenseDocument(exportFormat, modelContainer: modelContext.container,
                                                     currencyCode: config.ledgerCurrencyCode)
                if !Task.isCancelled { document = file }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        .fileExporter(
            isPresented: $document.isPresent(),
            document: document,
            contentType: document?.contentType ?? .json,
            defaultFilename: document?.filename
        ) { result in
            switch result {
            case .success:
                router.showToast(SageToast(message: "Saved expense backup file", kind: .success))
            case .failure(let error):
                showFileError(error)
            }
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: ExpenseDocument.readableContentTypes) { result in
            switch result {
            case .success(let url):
                selectedFile = ImportFile(url: url, currency: config.ledgerCurrencyCode)
            case .failure(let error):
                showFileError(error)
            }
        }
        .sheet(item: $selectedFile) { file in
            ImportReview(file: file)
        }
        .errorAlert("Could Not Complete", message: $errorMessage)
    }

    private func showFileError(_ error: Error) {
        if (error as? CocoaError)?.code != .userCancelled { errorMessage = error.localizedDescription }
    }
}

private struct ImportFile: Identifiable {
    let url: URL
    let currency: String
    var id: URL { url }
}

private struct ImportReview: View {
    let file: ImportFile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppConfiguration.self) private var config
    @Environment(AppRouter.self) private var router

    @State private var plan: ExpenseImportPlan?
    @State private var legacyCurrencyConsent = false
    @State private var importTask: Task<Void, Never>?
    @State private var completed = 0
    @State private var errorMessage: String?

    private var importer: ExpenseImportService { ExpenseImportService(modelContainer: modelContext.container) }

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section("Could Not Complete") {
                        Text(errorMessage).foregroundStyle(.red).textSelection(.enabled)
                    }
                }
                if let plan {
                    review(plan)
                } else if errorMessage == nil {
                    ProgressView("Preparing import")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Review Import")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if let importTask {
                        Button("Cancel Import") { importTask.cancel() }
                    } else {
                        Button(plan?.result.totalInserted == 0 ? "Done" : "Cancel") { dismiss() }
                    }
                }
            }
        }
        .macSheetSize(width: 480, height: 480)
        .interactiveDismissDisabled(importTask != nil)
        .task {
            guard plan == nil, errorMessage == nil else { return }
            do {
                let source = try await ExpenseDocument.read(from: file.url)
                guard !Task.isCancelled else { return }
                prepare(source, currency: file.currency)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        .onDisappear { importTask?.cancel() }
    }

    @ViewBuilder
    private func review(_ plan: ExpenseImportPlan) -> some View {
        let result = plan.result
        let hasRules = plan.source.ruleCount > 0
        Section("Summary") {
            LabeledContent("Currency", value: plan.currency)
            LabeledContent("Expenses to Add", value: String(result.inserted))
            LabeledContent("Expenses to Skip", value: String(result.skipped))
            if hasRules {
                LabeledContent("Recurring Rules to Add", value: String(result.insertedRules))
                LabeledContent("Recurring Rules to Skip", value: String(result.skippedRules))
            }
            LabeledContent("Tags to Create", value: String(result.newTags))
        }
        if importTask != nil {
            ProgressView(value: Double(completed), total: Double(result.totalInserted)) {
                Text(completed == result.totalInserted ? "Saving import" : "Preparing import")
            } currentValueLabel: {
                Text("\(completed) of \(result.totalInserted)")
            }
        } else if result.totalInserted == 0 {
            if hasRules {
                Text("All expenses and recurring rules are already present. Nothing will be saved.")
            } else {
                Text(plan.source.count == 0 ? "This file contains no expenses." : "All expenses are already present. Nothing will be saved.")
            }
        } else {
            let names = plan.unknownCSVTags
            if !names.isEmpty {
                Section {
                    ForEach(names, id: \.self) { name in
                        Toggle(name, isOn: Binding(
                            get: { plan.selectedCSVTags.contains(name) },
                            set: { selected in
                                if selected { self.plan?.selectedCSVTags.insert(name) }
                                else { self.plan?.selectedCSVTags.remove(name) }
                            }
                        ))
                    }
                    Button(plan.selectedCSVTags.isEmpty ? "Select All" : "Skip All") {
                        self.plan?.selectedCSVTags = plan.selectedCSVTags.isEmpty ? Set(names) : []
                    }
                } header: {
                    Text("New CSV Tags")
                } footer: {
                    Text("Choose which missing tags to create. Skipping a tag still imports its expenses.")
                }
            }
            if plan.source.requiresCurrencyConsent {
                Section {
                    Toggle("These amounts were entered in \(plan.currency)", isOn: $legacyCurrencyConsent)
                } header: {
                    Text("Confirm Legacy Currency")
                } footer: {
                    Text("This CSV has no currency information. Confirm before importing.")
                }
            }
            Section {
                Button(plan.source.isCSV ? "Add Every Row" : (hasRules ? "Add Missing Items" : "Add Missing Expenses")) {
                    startImport(plan)
                }
                .disabled(plan.source.requiresCurrencyConsent && !legacyCurrencyConsent)
            }
        }
    }

    private func prepare(_ source: ExpenseImportSource, currency: String, selection: Set<String>? = nil) {
        do {
            var review = try importer.plan(source, ledgerCurrencyCode: currency)
            let unknown = Set(review.unknownCSVTags)
            review.selectedCSVTags = selection?.intersection(unknown) ?? unknown
            plan = review
        } catch {
            plan = nil
            errorMessage = error.localizedDescription
        }
    }

    private func startImport(_ plan: ExpenseImportPlan) {
        guard importTask == nil else { return }
        completed = 0
        errorMessage = nil
        importTask = Task {
            defer { importTask = nil }
            do {
                let result = try await importer.execute(
                    plan, allowLegacy: legacyCurrencyConsent,
                    currencyGate: { config.ledgerCurrencyCode },
                    progress: { completed = $0 }
                )
                let message = plan.source.ruleCount > 0
                    ? "Added \(result.inserted) expenses and \(result.insertedRules) recurring rules; skipped \(result.skipped + result.skippedRules) existing items."
                    : "Added \(result.inserted) expenses; skipped \(result.skipped)."
                dismiss()
                router.showToast(SageToast(message: message, kind: .success))
            } catch is CancellationError {
                errorMessage = "Import cancelled. No expenses or recurring rules were saved."
            } catch {
                errorMessage = error.localizedDescription
                legacyCurrencyConsent = false
                prepare(plan.source, currency: config.ledgerCurrencyCode, selection: plan.selectedCSVTags)
            }
        }
    }
}

#Preview {
    @Previewable @State var container = try! SageModelContainer.make(for: .previewEmpty)

    NavigationStack {
        ExpenseBackupSettingsSection()
    }
    .environmentInjection(container: container)
}
