import SwiftUI
import SageKit

struct CentsFirstCurrencyField<Field: Hashable>: View {
    enum Layout { case form, header, keypad }

    @Environment(AppConfiguration.self) private var config
    @Environment(\.colorScheme) private var colorScheme
    @Binding var amount: Double?
    var focus: FocusState<Field?>.Binding
    var focusValue: Field
    var accessibilityIdentifier: String = "expense-amount-field"
    let layout: Layout

    @ScaledMetric private var amountFontSize: CGFloat
    @State private var digits = ""
    @State private var isRefund = false
    @State private var selection: TextSelection?
    @State private var rejectedNonDigitInput = false

    init(
        amount: Binding<Double?>,
        focus: FocusState<Field?>.Binding,
        focusValue: Field,
        accessibilityIdentifier: String = "expense-amount-field",
        layout: Layout = .form
    ) {
        self._amount = amount
        self.focus = focus
        self.focusValue = focusValue
        self.accessibilityIdentifier = accessibilityIdentifier
        self.layout = layout
        _amountFontSize = ScaledMetric(wrappedValue: layout == .header ? 52 : 48, relativeTo: .largeTitle)
        // Recreating the page must preserve the refund sign before the first keystroke.
        self._isRefund = State(initialValue: (amount.wrappedValue ?? 0) < 0)
    }

    private var currencyCode: String { config.ledgerCurrencyCode }
    private var fractionDigits: Int { LedgerCurrency.fractionDigits(for: currencyCode) }
    private var isFocused: Bool { focus.wrappedValue == focusValue }
    private var hasInvalidAmount: Bool {
        if let amount { return !MonetaryAmount.isValid(amount, currencyCode: currencyCode) }
        // Local digits can update before the parent amount binding catches up.
        return !digits.isEmpty && CentsFirstAmountInput.amount(
            for: digits,
            currencyCode: currencyCode,
            isRefund: isRefund
        ) == nil
    }

    private var displayValue: String {
        if let amount {
            if !MonetaryAmount.isValid(amount, currencyCode: currencyCode) {
                return "\(amount.formatted(.number.precision(.fractionLength(0...16)))) \(currencyCode)"
            }
            return amount.currencyString(code: currencyCode)
        }
        let value = (Double(digits) ?? 0) / pow(10, Double(fractionDigits))
        return value.isFinite ? (value * (isRefund ? -1 : 1)).currencyString(code: currencyCode) : "Amount too large"
    }

    private var input: Binding<String> {
        Binding(get: { digits }, set: { text in
            guard text.unicodeScalars.allSatisfy({ $0.properties.generalCategory == .decimalNumber }) else {
                rejectedNonDigitInput = true
                return
            }
            rejectedNonDigitInput = false
            digits = CentsFirstAmountInput.normalizedDigits(text)
            amount = CentsFirstAmountInput.amount(for: digits, currencyCode: currencyCode, isRefund: isRefund)
        })
    }

    private var transactionMenu: some View {
        Menu {
            Picker("Transaction type", selection: $isRefund) {
                Text("Expense")
                    .tag(false)
                    .accessibilityIdentifier("expense-amount-type-expense")
                Text("Refund")
                    .tag(true)
                    .accessibilityIdentifier("expense-amount-type-refund")
            }
            if amount != nil || !digits.isEmpty {
                Button("Clear Amount", systemImage: "delete.left") {
                    digits = ""
                    amount = nil
                    rejectedNonDigitInput = false
                }
            }
        } label: {
            HStack(spacing: 4) {
                if layout == .header {
                    Image(systemName: isRefund ? "arrow.down.left" : "arrow.up.right")
                }
                Text(isRefund ? "Refund" : "Expense")
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
            }
            .font(layout == .header ? .subheadline.weight(.semibold) : .subheadline)
            .foregroundStyle(layout == .header ? DashboardCardStyle.label : isRefund ? .primary : .secondary)
            .padding(.horizontal, layout == .header ? 14 : 0)
            .padding(.vertical, layout == .header ? 8 : 0)
            .glassEffect(layout == .header ? .regular.interactive() : .identity, in: .capsule)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
        }
        .accessibilityIdentifier("expense-amount-type")
        .accessibilityLabel("Transaction type")
        .accessibilityValue(isRefund ? "Refund" : "Expense")
        .accessibilityInputLabels(["Transaction type", "Expense", "Refund"])
    }

    private var amountFont: Font {
        .system(size: amountFontSize, weight: layout == .header ? .bold : .semibold, design: .rounded)
    }

    private var formattedAmount: some View {
        let color: Color = layout == .header && colorScheme == .light ? .onSage : .primary
        return Text(displayValue)
            .font(amountFont)
            .monospacedDigit()
            .foregroundStyle(amount == nil && digits.isEmpty ? .secondary : color)
            .lineLimit(1)
            .minimumScaleFactor(0.3)
    }

    var body: some View {
        VStack(alignment: layout == .header ? .center : .leading, spacing: layout == .header ? 2 : 8) {
            if layout == .header {
                Text("Amount")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(DaylightBackground.secondaryLabel)
                    .accessibilityHidden(true)
            } else {
                HStack {
                    Text(layout == .keypad ? "Transaction type" : "Amount")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    transactionMenu
                }
            }

            if layout == .keypad {
                formattedAmount
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .padding(.vertical, 12)
                    .accessibilityIdentifier(accessibilityIdentifier)
                    .accessibilityLabel("Amount")
                    .accessibilityValue(displayValue)

                ExpenseAmountKeypad(digits: input)
            } else {
                // Keep the native field focusable and accessible under the formatted amount.
                TextField("", text: input, selection: $selection)
                    .font(amountFont)
                    .foregroundStyle(.clear)
                    .tint(.clear)
                    .keyboardType(.numberPad)
                    .autocorrectionDisabled()
                    .focused(focus, equals: focusValue)
                    .frame(minHeight: 60)
                    .overlay(alignment: layout == .header ? .center : .leading) {
                        HStack(spacing: 8) {
                            formattedAmount
                            if isFocused {
                                RoundedRectangle(cornerRadius: 1)
                                    .fill(.sageAccent)
                                    .frame(width: 2, height: 32)
                            }
                        }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                    .accessibilityIdentifier(accessibilityIdentifier)
                    .accessibilityLabel("Amount")
                    .accessibilityValue(displayValue)
                    .accessibilityHint(fractionDigits == 0 ? "Enter the amount using number keys" : "Enter digits; the decimal separator is added automatically")
                if layout == .header {
                    transactionMenu
                }
            }

            if rejectedNonDigitInput || hasInvalidAmount {
                Text(rejectedNonDigitInput
                     ? "Use digits only. To enter a refund, choose Refund above."
                     : "To change this amount, clear and re-enter it. " + MonetaryAmount.validationMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onChange(of: selection) {
            // Minor-unit entry is a right-to-left register, not an editable decimal string.
            if let selection, case let .selection(range) = selection.indices,
               range != digits.endIndex..<digits.endIndex {
                self.selection = TextSelection(insertionPoint: digits.endIndex)
            }
        }
        .onChange(of: isFocused) { _, focused in
            if focused { selection = TextSelection(insertionPoint: digits.endIndex) }
        }
        .onChange(of: amount, initial: true) { _, value in
            let current = CentsFirstAmountInput.amount(for: digits, currencyCode: currencyCode, isRefund: isRefund)
            guard current != value else { return }
            // History, receipt imports and edits must never round or rewrite the model.
            digits = CentsFirstAmountInput.digits(for: value, currencyCode: currencyCode)
            if let value { isRefund = value < 0 }
        }
        .onChange(of: currencyCode) {
            // Rebuild the register from the amount, never reinterpret old minor-unit digits.
            digits = CentsFirstAmountInput.digits(for: amount, currencyCode: currencyCode)
            selection = TextSelection(insertionPoint: digits.endIndex)
        }
        .onChange(of: isRefund) { _, refund in
            if let amount, (amount < 0) != refund {
                self.amount = refund ? -abs(amount) : abs(amount)
            }
        }
    }
}

#Preview {
    @Previewable @State var amount: Double? = nil
    @Previewable @FocusState var focus: Bool?
    CentsFirstCurrencyField(amount: $amount, focus: $focus, focusValue: true)
        .padding()
        .environment(AppConfiguration.preview)
}
