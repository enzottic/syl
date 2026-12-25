import Foundation
import SwiftData
import Testing
@testable import SageKit

@MainActor
struct DeletedExpenseTests {
    @Test(arguments: [true, false])
    func noticesAnExpenseDeletedElsewhere(inAnotherContext: Bool) throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        let expense = Expense(name: "Coffee", amount: 4, category: .wants)
        store.context.insert(expense)
        try store.save()
        #expect(try store.context.stillContains(expense))

        if inAnotherContext {
            try store.deleteExpenseAndSave(id: expense.id)
        } else {
            store.context.delete(expense)
            try store.save()
        }
        #expect(try !store.context.stillContains(expense))
    }
}
