import SwiftUI
import SageKit

struct MonthlyOverviewHeader: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 48
    @AppStorage("dashboardShowsRemaining") private var showsRemaining = false

    @Binding var month: Date
    let totalSpent: Double

    private var totalBudget: Double { Double(config.totalMonthlyIncome) }
    private var status: BudgetStatus { BudgetStatus(spent: totalSpent, budget: totalBudget) }

    var body: some View {
        VStack(spacing: 8) {
            if horizontalSizeClass == .regular {
                MonthPickerButton(month: $month, allowsFutureMonths: false)
                    .accessibilityIdentifier("dashboard-month-picker")
                    #if os(iOS)
                    .padding(.vertical, -10)
                    #endif
            }
            gauge
        }
        .fontDesign(.rounded)
        .multilineTextAlignment(.center)
        .foregroundStyle(colorScheme == .dark ? Color.primary : .onSage)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
    }

    private var gauge: some View {
        let (title, amount) = reading
        let value = amount.currencyStringRounded(code: config.ledgerCurrencyCode)
        let fraction = status.hasBudget ? totalSpent / totalBudget : 0
        let progress = min(max(fraction, 0), 1)
        let tint: Color = status.isOverBudget ? .red : .sageTint
        let label = VStack(spacing: 2) {
            title.font(.subheadline.weight(.medium))
            Text(value)
                .font(.system(size: amountSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(value: amount))
                .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: amount)
                .lineLimit(1)
                .minimumScaleFactor(0.25)
        }
        let share = fraction.formatted(.percent.precision(.fractionLength(0)))
        return Button {
            showsRemaining.toggle()
        } label: {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 12) {
                    label
                    ProgressView(value: progress).tint(tint)
                }
            } else {
                ArcProgressGauge(progress: progress, tint: tint)
                    .animation(reduceMotion ? nil : .dashboardProgress, value: progress)
                    .overlay {
                        label
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(.horizontal, 42)
                            .padding(.top, 44)
                            .padding(.bottom, 8)
                    }
                    .frame(maxWidth: horizontalSizeClass == .regular ? 300 : 260)
                    .contentShape(.rect)
            }
        }
        .buttonStyle(.plain)
        .disabled(!status.hasBudget)
        .sensoryFeedback(.selection, trigger: showsRemaining)
        .accessibilityIdentifier("dashboard-monthly-overview")
        .accessibilityLabel(title)
        .accessibilityValue(status.hasBudget ? Text("\(value), \(share) used") : Text(value))
        .accessibilityHint("Switch between spent and remaining", isEnabled: status.hasBudget)
    }

    private var reading: (title: Text, amount: Double) {
        switch status {
        case .overBudget(let amount) where showsRemaining: (Text("Over budget"), amount)
        case .underBudget(let amount) where showsRemaining: (Text("Remaining"), amount)
        default: (Text("Total spent"), totalSpent)
        }
    }
}

#Preview {
    MonthlyOverviewHeader(month: .constant(.now), totalSpent: 1200)
        .background { DaylightBackground() }
        .environmentInjection()
}
