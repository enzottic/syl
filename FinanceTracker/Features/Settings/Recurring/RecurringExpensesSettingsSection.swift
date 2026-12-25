import SwiftUI
import SwiftData
import SageKit

struct RecurringExpensesSettingsSection: View {
    @Environment(AppRouter.self) var router
    @Environment(\.modelContext) private var modelContext
    @Environment(\.relativeDateReference) private var referenceDate

    @Query private var rules: [RecurringExpenseRule]

    @State private var ruleToEdit: RecurringExpenseRule? = nil
    @State private var ruleToDelete: RecurringExpenseRule? = nil

    var body: some View {
        let upcoming = UpcomingRecurringRule.sorted(rules, asOf: referenceDate)
        SageList {
            if upcoming.isEmpty {
                ContentUnavailableView(
                    "No Active Recurring Expenses",
                    systemImage: "arrow.trianglehead.clockwise",
                    description: Text("Turn on Recurring when adding an expense to manage its schedule here.")
                )
                .frame(maxWidth: .infinity)
            } else {
                ForEach(upcoming) { item in
                    let rule = item.rule
                    Button {
                        ruleToEdit = rule
                    } label: {
                        HStack(spacing: 6) {
                            DashboardBillRow(rule: rule, date: item.date, style: .schedule)
                            Image(systemName: "chevron.forward")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(.vertical, 6)
                    .swipeActions {
                        Button("Delete") { ruleToDelete = rule }
                            .tint(.red)
                    }
                    .contextMenu {
                        Button("Edit") { ruleToEdit = rule }
                        Button("Delete", role: .destructive) { ruleToDelete = rule }
                    }
                }
            }
        }
        .gradientBackground()
        .sheet(item: $ruleToEdit) { rule in
            EditRecurringRuleSheet(rule: rule)
                .presentationBackground(.sageBackground)
                .presentationDetents([.large])
        }
        .navigationTitle("Recurring Expenses")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Delete Recurring Rule?", isPresented: $ruleToDelete.isPresent(), presenting: ruleToDelete) { rule in
            Button("Delete Rule", role: .destructive) {
                ruleToDelete = nil
                do {
                    try RecurringExpenseService(modelContext: modelContext).recordDueExpenses(for: rule)
                    modelContext.delete(rule)
                    try modelContext.save()
                    router.showToast(SageToast(message: "Expense Recurrence Rule Deleted", kind: .success))
                } catch {
                    modelContext.rollback()
                    router.showToast(SageToast(message: "Syl could not delete this recurring rule. Please try again.", kind: .error))
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { rule in
            Text("'\(rule.name)' will stop generating future expenses. Past expenses will not be deleted.")
        }
    }
}

#Preview {
    @Previewable @State var container = try! SageModelContainer.makeRecurringPreview()

    NavigationStack {
        RecurringExpensesSettingsSection()
    }
    .environmentInjection(container: container)
}
