import SwiftUI

struct ExpenseDetailRow: View {
    let name: String
    let amount: String

    var body: some View {
        DashboardPair(alignment: .firstTextBaseline) {
            Text(name).font(DashboardCardStyle.row)
        } trailing: {
            Text(amount).font(DashboardCardStyle.amount)
        }
        .accessibilityElement(children: .combine)
    }
}
