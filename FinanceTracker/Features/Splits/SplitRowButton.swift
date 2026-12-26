import SwiftUI

struct SplitRowButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "person.2")
                    .font(.system(size: 17))
                    .foregroundStyle(Color.sageTint)
                    .frame(width: 24)
                Text("Split with others")
                    .font(DashboardCardStyle.row)
                    .foregroundStyle(Color.sageTint)
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DashboardCardStyle.secondary)
            }
            // Extends into the padding around the row.
            .contentShape(.rect.inset(by: -14))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("split-expense-button")
    }
}
