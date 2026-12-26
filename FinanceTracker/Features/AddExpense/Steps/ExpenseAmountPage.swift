import SwiftUI

struct ExpenseAmountPage: View {
    @Binding var amount: Double?
    var title = String(localized: "Amount")
    var explanation: String?
    var allowsRefund = true
    var onSubmit: () -> Void
    @FocusState private var focusedField: Bool?

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Text(title)
                    .font(explanation == nil ? .headline : .title2.bold())
                if let explanation {
                    Text(explanation)
                        .font(.subheadline)
                        .foregroundStyle(DashboardCardStyle.secondary)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)

            CentsFirstCurrencyField(
                amount: $amount,
                focus: $focusedField,
                focusValue: true,
                layout: .keypad,
                allowsRefund: allowsRefund
            )
        }
        .background {
            Button("Next", action: onSubmit)
                .keyboardShortcut(.return, modifiers: [])
                .hidden()
                .accessibilityHidden(true)
        }
    }
}
