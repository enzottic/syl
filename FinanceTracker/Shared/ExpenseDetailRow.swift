import SwiftUI

struct ExpenseDetailRow: View {
    let name: String
    let amount: String

    var body: some View {
        let title = Text(name).fontWeight(.semibold)
        let value = Text(amount).fontWeight(.medium).monospacedDigit()
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                title
                Spacer(minLength: 8)
                value
            }
            VStack(alignment: .leading, spacing: 3) {
                title
                value
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
