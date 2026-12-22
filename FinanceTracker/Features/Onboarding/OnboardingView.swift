import SwiftUI
import SwiftData
import SageKit
import UserNotifications

struct OnboardingView: View {
    @Environment(AppConfiguration.self) var config
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @Environment(\.categoryColors) private var categoryColors
    @Environment(LedgerUpdates.self) private var ledgerUpdates: LedgerUpdates?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var incomeFontSize = 64

    let isFinishing: Bool
    let onFinish: () -> Void

    @State private var currentStep: OnboardingStep = .welcome
    @State private var incomeText = ""
    @State private var incomeError: LocalizedStringKey?
    @State private var rejectedDigitCount = 0
    @State private var incomeFrequency: IncomeFrequency = .monthly
    @State private var selectedCurrencyCode = LedgerCurrency.suggestedCode()
    @State private var didLoadCurrency = false
    @State private var needsPercent: Double = 50
    @State private var wantsPercent: Double = 30
    @State private var tagTemplates = ExpenseTag.suggestedTags
    @State private var selectedTagNames: Set<String> = Set(ExpenseTag.suggestedTags.map(\.name))
    @State private var recurringRemindersEnabled = false
    @State private var dailyReminderEnabled = false
    @State private var requestingNotificationPermission = false
    @State private var notificationPermissionError: String?
    @State private var notificationAuthorizationStatus: UNAuthorizationStatus = .notDetermined
    @State private var completionErrorMessage: String?

    enum OnboardingStep: Int, CaseIterable, Hashable {
        case welcome, budget, allocation, sync, tags, reminders, complete

        var buttonIdentifier: String {
            switch self {
            case .welcome: "onboarding-get-started-button"
            case .budget: "onboarding-budget-continue-button"
            case .allocation: "onboarding-allocation-continue-button"
            case .sync: "onboarding-sync-continue-button"
            case .tags: "onboarding-tags-continue-button"
            case .reminders: "onboarding-reminders-continue-button"
            case .complete: "onboarding-start-tracking-button"
            }
        }
    }

    private var savingsPercent: Double { round(max(0, 100 - needsPercent - wantsPercent)) }
    private var monthlyIncome: Int? {
        Int(incomeText).map { incomeFrequency.monthlyIncome(for: $0) }
    }
    private var income: Double { Double(monthlyIncome ?? 0) }
    private var monthlyEquivalent: Int? {
        guard incomeFrequency != .monthly, let monthlyIncome, monthlyIncome > 0 else { return nil }
        return monthlyIncome
    }

    init(step: OnboardingStep = .welcome, isFinishing: Bool = false, onFinish: @escaping () -> Void) {
        _currentStep = State(initialValue: step)
        self.isFinishing = isFinishing
        self.onFinish = onFinish
    }

    var body: some View {
        NavigationStack {
            OnboardingPage(step: currentStep, isFinishing: isFinishing) {
                if currentStep == .budget || currentStep == .allocation {
                    incomeHeader
                } else if currentStep == .tags {
                    Text("You can add more later")
                        .font(.callout)
                        .foregroundStyle(DaylightBackground.secondaryLabel)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } content: {
                pageContent
            } footer: {
                if currentStep == .welcome {
                    getStartedButton
                } else {
                    navigationControls
                }
            }
            .background(DaylightBackground.surface.ignoresSafeArea())
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #else
            .toolbarBackground(.hidden, for: .windowToolbar)
            .toolbar(removing: .title)
            #endif
            .errorAlert("Could not finish setup", message: $completionErrorMessage)
        }
        .fontDesign(.rounded)
        .tint(.sageTint)
        .sensoryFeedback(.warning, trigger: rejectedDigitCount)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            notificationAuthorizationStatus = await UNNotificationClient().authorizationStatus()
        }
        .onAppear {
            guard !didLoadCurrency else { return }
            didLoadCurrency = true
            recurringRemindersEnabled = config.billRemindersEnabled
            dailyReminderEnabled = config.dailyExpenseReminderEnabled
            selectedCurrencyCode = config.ledgerCurrencyCode
        }
    }

    private var getStartedButton: some View {
        Button {
            move(to: .budget)
        } label: {
            HStack(spacing: 16) {
                Text("Get Started")
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Image(systemName: "arrow.right")
                    .accessibilityHidden(true)
            }
            .font(.headline)
            .foregroundStyle(colorScheme == .dark ? Color.onSage : .sageBackground)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(colorScheme == .dark ? Color.sage : .onSage, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(OnboardingStep.welcome.buttonIdentifier)
        .frame(maxWidth: 520)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private var navigationControls: some View {
        VStack(spacing: 16) {
            ProgressView(value: Double(currentStep.rawValue), total: Double(OnboardingStep.allCases.count - 1))
                .progressViewStyle(.linear)
                .tint(.sage)
                .accessibilityLabel("Setup progress")
                .accessibilityValue(Text("Step \(currentStep.rawValue) of \(OnboardingStep.allCases.count - 1)"))
                .accessibilityIdentifier("onboarding-progress")

            HStack(spacing: 12) {
                Button {
                    move(to: OnboardingStep(rawValue: currentStep.rawValue - 1) ?? .welcome)
                } label: {
                    if dynamicTypeSize.isAccessibilitySize {
                        Image(systemName: "chevron.backward")
                            .frame(minWidth: 28, minHeight: 44)
                    } else {
                        Text("Back")
                            .frame(minWidth: 52, minHeight: 44)
                    }
                }
                .font(.headline)
                .buttonStyle(.glass)
                .buttonBorderShape(.roundedRectangle(radius: 22))
                .accessibilityLabel("Back")
                .accessibilityIdentifier("onboarding-back-button")

                Button {
                    if currentStep == .complete {
                        completeOnboarding()
                    } else if let next = OnboardingStep(rawValue: currentStep.rawValue + 1) {
                        move(to: next)
                    }
                } label: {
                    OnboardingFade(id: currentStep == .complete) {
                        Text(requestingNotificationPermission ? "Requesting permission..." : currentStep == .complete ? "Finish" : "Continue")
                            .font(.headline)
                            .lineLimit(requestingNotificationPermission ? nil : 1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(.onSage)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.roundedRectangle(radius: 22))
                .tint(.sage)
                .disabled(currentStep == .budget && (monthlyIncome ?? 0) <= 0)
                .accessibilityIdentifier(currentStep.buttonIdentifier)
            }
        }
        .disabled(requestingNotificationPermission)
        .frame(maxWidth: 520)
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var pageContent: some View {
        switch currentStep {
        case .welcome: EmptyView()
        case .budget: budgetPage
        case .allocation, .complete: budgetSummary
        case .sync: syncPage
        case .tags: tagsPage
        case .reminders: remindersPage
        }
    }

    private var incomeHeader: some View {
        let editing = currentStep == .budget
        let value = (editing ? Int(incomeText) : monthlyIncome) ?? 0
        let display = value.currencyString(code: selectedCurrencyCode)
        let caption: LocalizedStringKey = "Monthly income"
        let payLabel = Text("Take-home pay in")
            .foregroundStyle(DaylightBackground.secondaryLabel)
        let amount = Text(display)
            .font(.system(size: incomeFontSize, weight: .bold, design: .rounded))
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(value)))
            .foregroundStyle(colorScheme == .dark ? Color.primary : .onSage)
            .opacity(value == 0 ? 0.45 : 1)
            .lineLimit(1)
            .minimumScaleFactor(0.25)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, minHeight: 74)
            .accessibilityIdentifier(editing ? "onboarding-income-field" : "onboarding-plan-total")
            .accessibilityLabel(editing ? "Take-home income" : caption)
            .accessibilityValue(display)
            .accessibilityHint("Enter your income in whole currency units, \(incomeFrequency.periodDescription)", isEnabled: editing)

        return VStack(spacing: 0) {
            if editing && dynamicTypeSize.isAccessibilitySize {
                // Keep the amount next to the keypad when the header needs to scroll.
                VStack(spacing: 6) {
                    payLabel
                    currencyPicker
                    incomeFrequencyPicker.pickerStyle(.menu)
                }
            }

            amount
            OnboardingFade(id: editing) {
                if editing {
                    VStack(spacing: 0) {
                        if let monthlyEquivalent {
                            monthlyEquivalentLabel(monthlyEquivalent)
                                .transition(.opacity.combined(with: .offset(y: -4)))
                        }
                        if !dynamicTypeSize.isAccessibilitySize {
                            HStack(spacing: 4) {
                                payLabel
                                currencyPicker
                            }
                        }
                    }
                    .animation(reduceMotion ? nil : .smooth(duration: 0.23), value: monthlyEquivalent)
                } else {
                    Text(caption)
                        .foregroundStyle(DaylightBackground.secondaryLabel)
                        .frame(minHeight: 44)
                        .accessibilityHidden(true)
                }
            }
            // Reserve the conversion line so changing frequency doesn't move the amount or keypad.
            .frame(minHeight: dynamicTypeSize.isAccessibilitySize ? nil : 64)
        }
        .font(.callout)
        .multilineTextAlignment(.center)
    }

    private func monthlyEquivalentLabel(_ amount: Int) -> some View {
        let label = Text("Monthly equivalent")
            .foregroundStyle(DaylightBackground.secondaryLabel)
        let value = Text(amount.currencyString(code: selectedCurrencyCode))
            .fontWeight(.semibold)
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(amount)))
            .accessibilityIdentifier("onboarding-monthly-equivalent")

        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                label
                value
            }
            VStack(spacing: 2) {
                label
                value
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
        }
        .font(.subheadline)
        .accessibilityElement(children: .contain)
        .accessibilityHint(incomeFrequency.calculationDescription)
    }

    private var incomeDigits: Binding<String> {
        Binding(get: { incomeText }, set: { digits in
            guard digits.count <= 8 else {
                rejectedDigitCount += 1
                return
            }
            guard digits != "0" else {
                incomeError = "Enter an amount above zero."
                return
            }
            incomeError = nil
            incomeText = digits
        })
    }

    private var budgetPage: some View {
        VStack(spacing: 0) {
            if !dynamicTypeSize.isAccessibilitySize {
                incomeFrequencyPicker.pickerStyle(.segmented)
            }

            VStack(spacing: 0) {
                if let incomeError {
                    Text(incomeError)
                        .foregroundStyle(DaylightBackground.secondaryLabel)
                }
            }
            .font(.subheadline)
            .frame(minHeight: dynamicTypeSize.isAccessibilitySize ? nil : 24)

            ExpenseAmountKeypad(digits: incomeDigits)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        #if os(macOS)
        .digitKeyEntry(incomeDigits)
        #endif
    }

    private var incomeFrequencyPicker: some View {
        Picker("Pay frequency", selection: $incomeFrequency) {
            ForEach(IncomeFrequency.allCases) { frequency in
                Text(frequency.rawValue).tag(frequency)
            }
        }
        .labelsHidden()
        .frame(minHeight: 44)
        .accessibilityIdentifier("onboarding-income-frequency-picker")
    }

    private var currencyPicker: some View {
        Picker("Currency", selection: $selectedCurrencyCode) {
            ForEach(LedgerCurrency.supportedCodes, id: \.self) { code in
                Text("\(code) - \(Locale.current.localizedString(forCurrencyCode: code) ?? code)")
                    .tag(code)
                    .accessibilityIdentifier("onboarding-currency-\(code)")
            }
        } currentValueLabel: {
            Text(selectedCurrencyCode)
        }
        .pickerStyle(.menu)
        .fontWeight(.semibold)
        .labelsHidden()
        #if os(macOS)
        .fixedSize()
        #endif
        .frame(minHeight: 44)
        .accessibilityIdentifier("onboarding-currency-picker")
        .accessibilityValue(selectedCurrencyCode)
    }

    private var budgetSummary: some View {
        // Move all three labels into the rows if a share is too narrow for its text and handles.
        let showsBarPercentages = currentStep == .allocation && !dynamicTypeSize.isAccessibilitySize
            && needsPercent >= 20 && wantsPercent >= 25 && savingsPercent >= 20

        func row(_ title: LocalizedStringKey, icon: String, percentage: Double) -> some View {
            BudgetSummaryRow(
                title: title, icon: icon, percentage: percentage, showsPercentage: !showsBarPercentages,
                income: income, currencyCode: selectedCurrencyCode
            )
        }

        return VStack(spacing: 14) {
            if currentStep == .allocation {
                BudgetAllocationBar(
                    needsPercent: $needsPercent, wantsPercent: $wantsPercent,
                    showsPercentages: showsBarPercentages
                )
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    monthlyBudgetTotal
                    allocationBar
                }
            }

            VStack(spacing: 0) {
                row("Needs", icon: "house.fill", percentage: needsPercent)
                Divider().padding(.leading, 38)
                row("Wants", icon: "cart.fill", percentage: wantsPercent)
                Divider().padding(.leading, 38)
                row("Savings", icon: "banknote.fill", percentage: savingsPercent)
            }
        }
    }

    private var monthlyBudgetTotal: some View {
        let value = monthlyIncome ?? 0
        let display = value.currencyString(code: selectedCurrencyCode)
        let amount = Text(display)
            .font(.largeTitle.bold())
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .textSelection(.enabled)
            .accessibilityIdentifier("onboarding-plan-total")
            .accessibilityLabel("Monthly budget")
            .accessibilityValue(display)
        let period = Text("per month")
            .font(.callout)
            .foregroundStyle(DaylightBackground.secondaryLabel)
            .accessibilityHidden(true)

        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                amount
                period
            }
            VStack(alignment: .leading, spacing: 2) {
                amount
                period
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var syncPage: some View {
        VStack(spacing: 20) {
            if config.supportsCloudSync {
                Text("Syl automatically syncs expenses and supported settings with your private iCloud storage when available.")
                Text("You can manage Syl’s iCloud access in the Settings app.")
                    .font(.subheadline)
                    .foregroundStyle(DaylightBackground.secondaryLabel)
            } else {
                Text("This dev build keeps expenses and settings on this device, separate from your main Syl install.")
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("onboarding-sync-description")
    }

    private var tagsPage: some View {
        VStack(alignment: .trailing, spacing: 6) {
            Button(selectedTagNames.count == tagTemplates.count ? "Clear" : "Select all") {
                selectedTagNames = selectedTagNames.count == tagTemplates.count ? [] : Set(tagTemplates.map(\.name))
            }
            .buttonStyle(.borderless)
            .font(.callout.weight(.semibold))
            .frame(minHeight: 44)
            .accessibilityIdentifier("onboarding-select-all-tags-button")

            TagFlowGrid(tags: tagTemplates, selectedTagNames: $selectedTagNames)
        }
    }

    private var remindersPage: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 24) {
                reminderToggle("Recurring expenses", description: "Get a reminder before recurring expenses are due.",
                               isOn: $recurringRemindersEnabled)
                    .accessibilityIdentifier("onboarding-recurring-reminders-toggle")

                Divider()

                reminderToggle("Daily reminder", description: "Remember to add your expenses at the end of the day.",
                               isOn: $dailyReminderEnabled)
                    .accessibilityIdentifier("onboarding-daily-reminder-toggle")
            }
            .disabled(requestingNotificationPermission || notificationAuthorizationStatus == .denied)
            .tint(.sage)
            #if os(macOS)
            .toggleStyle(CardRowToggleStyle())
            #endif

            if notificationAuthorizationStatus == .denied {
                NotificationPermissionNotice()
            }
            if let notificationPermissionError {
                Text(notificationPermissionError)
                    .font(.subheadline)
                    .foregroundStyle(DaylightBackground.secondaryLabel)
            }
        }
    }

    private func reminderToggle(_ title: LocalizedStringKey, description: LocalizedStringKey,
                                isOn: Binding<Bool>) -> some View {
        Toggle(isOn: Binding(
            get: { isOn.wrappedValue && notificationAuthorizationStatus != .denied },
            set: {
                isOn.wrappedValue = $0
                if $0 { requestNotificationPermission() }
            }
        )) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.headline)
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(DaylightBackground.secondaryLabel)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var allocationBar: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                categoryColors.needs.frame(width: geometry.size.width * needsPercent / 100)
                categoryColors.wants.frame(width: geometry.size.width * wantsPercent / 100)
                categoryColors.savings.frame(width: geometry.size.width * savingsPercent / 100)
            }
        }
        .frame(height: 10)
        .clipShape(.capsule)
        .accessibilityHidden(true)
    }

    private func move(to step: OnboardingStep) {
        guard step != currentStep else { return }
        incomeError = nil
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) {
            currentStep = step
        }
    }

    private func requestNotificationPermission() {
        guard !requestingNotificationPermission, ledgerUpdates != nil else { return }
        notificationPermissionError = nil
        requestingNotificationPermission = true
        Task { @MainActor in
            defer { requestingNotificationPermission = false }
            do {
                notificationAuthorizationStatus = try await UNNotificationClient().requestPermissionIfNeeded()
            } catch {
                notificationPermissionError = "Syl could not request notification permission. You can finish setup and try again from Settings. \(error.localizedDescription)"
            }
        }
    }

    private func completeOnboarding() {
        guard !isFinishing else { return }
        guard let monthlyIncome, monthlyIncome > 0,
              let allocation = MonthlyBudget.Allocation(
                needs: needsPercent / 100, wants: wantsPercent / 100, savings: savingsPercent / 100
              ) else {
            completionErrorMessage = "Enter a monthly income and allocate 100% of your budget."
            return
        }
        do {
            // Tags from another device may have synced in already.
            let existingNames = Set(try modelContext.fetch(FetchDescriptor<ExpenseTag>()).map { $0.name.lowercased() })
            for tag in tagTemplates where selectedTagNames.contains(tag.name)
                && !existingNames.contains(tag.name.lowercased()) {
                modelContext.insert(tag)
            }
            try modelContext.save()
        } catch {
            modelContext.rollback()
            completionErrorMessage = "Syl could not finish setup. \(error.localizedDescription)"
            return
        }

        config.ledgerCurrencyCode = selectedCurrencyCode
        config.totalMonthlyIncome = monthlyIncome
        config.allocation = allocation
        config.billRemindersEnabled = recurringRemindersEnabled
        config.dailyExpenseReminderEnabled = dailyReminderEnabled
        config.markSetupComplete()
        WhatsNewStore.markCurrentVersionSeen()
        onFinish()
    }
}

#Preview("welcome") { OnboardingView(step: .welcome) {}.environmentInjection(empty: true) }
#Preview("budget") { OnboardingView(step: .budget) {}.environmentInjection(empty: true) }
#Preview("allocation") { OnboardingView(step: .allocation) {}.environmentInjection(empty: true) }
#Preview("sync") { OnboardingView(step: .sync) {}.environmentInjection(empty: true) }
#Preview("tags") { OnboardingView(step: .tags) {}.environmentInjection(empty: true) }
#Preview("reminders") { OnboardingView(step: .reminders) {}.environmentInjection(empty: true) }
#Preview("complete") { OnboardingView(step: .complete) {}.environmentInjection(empty: true) }
