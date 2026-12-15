import SwiftUI

struct SageToolbar: ToolbarContent {
    @Environment(AppRouter.self) private var appRouter
    @Binding var month: Date
    var isNextDisabled: Bool = false
    
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarLeading) {
            Button { moveMonth(by: -1) } label: {
                Label("Previous Month", systemImage: "chevron.left")
            }

            Button { moveMonth(by: 1) } label: {
                Label("Next Month", systemImage: "chevron.right")
            }
            .disabled(isNextDisabled)
        }

        if UIDevice.current.userInterfaceIdiom == .pad {
            ToolbarItem(placement: .topBarTrailing) {
                addButton
            }
        }
    }

    private func moveMonth(by offset: Int) {
        month = Calendar.current.date(byAdding: .month, value: offset, to: month) ?? month
    }

    private var addButton: some View {
        Button {
            appRouter.addExpense()
        } label: {
            Image(systemName: "plus")
                .foregroundStyle(.onSage)
        }
        .accessibilityLabel("Add Expense")
        .accessibilityIdentifier("add-expense-button")
        .tint(.sage)
        .buttonStyle(.borderedProminent)
    }
}
