import SwiftUI
import SageKit

struct ExpenseCategoryPage: View {
    @Binding var category: ExpenseCategory

    var body: some View {
        VStack(spacing: 20) {
            Text("Category")
                .font(.headline)
                .frame(maxWidth: .infinity)

            ExpenseCategoryTiles(category: $category)
                .sensoryFeedback(.selection, trigger: category)
        }
    }
}
