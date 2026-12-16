import SwiftUI
import SwiftData
import SageKit

struct DashboardView: View {
    @Environment(AppRouter.self) private var appRouter
    @Environment(\.relativeDateReference) private var referenceDate
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedMonth = Date.now

    var body: some View {
        @Bindable var appRouter = appRouter
        NavigationStack(path: $appRouter.homePath) {
            DashboardWidgets(month: selectedMonth, referenceDate: referenceDate)
                .navigationTitle(horizontalSizeClass == .regular ? "" : selectedMonth.formatted(.dateTime.month(.wide).year()))
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.hidden, for: .navigationBar)
                .background(.sageBackground)
                .toolbar {
                    SageToolbar(month: $selectedMonth, isNextDisabled: isCurrent)
                }
                .detailRouteDestinations(in: .home)
                .onChange(of: referenceDate) { previous, current in
                    if !isCurrent && Calendar.current.isDate(selectedMonth, equalTo: previous, toGranularity: .month) {
                        selectedMonth = current
                    }
                }
        }
    }

    private var isCurrent: Bool {
        Calendar.current.isDate(selectedMonth, equalTo: referenceDate, toGranularity: .month)
    }
}

private struct DashboardWidgets: View {
    @Environment(AppConfiguration.self) private var config
    @State private var isAtTop = true
    @Query private var comparisonWindow: [Expense]
    @Query private var recurringRules: [RecurringExpenseRule]
    @Query private var scheduledExpenses: [Expense]
    let month: DateInterval
    let referenceDate: Date

    init(month: Date, referenceDate: Date) {
        let calendar = Calendar.current
        let interval = calendar.dateInterval(of: .month, for: month)!
        let previous = calendar.date(byAdding: .month, value: -1, to: interval.start)!
        let week = SpendingCalendarMonth.weekInterval(in: interval, now: referenceDate, calendar: calendar)
        let end = max(interval.end, week?.end ?? interval.end)
        self.month = interval
        self.referenceDate = referenceDate
        _comparisonWindow = Query(ExpenseFetchDescriptors.range(start: previous, end: end))
        // A moved expense still occupies its original scheduled date.
        _scheduledExpenses = Query(ExpenseFetchDescriptors.recurringScheduled(in: DateInterval(start: interval.start, end: end)))
    }

    private struct Cards {
        let calendar: SpendingCalendarMonth
        let recentExpenses: [Expense]
        let totals: SpendingTotals
        let tags: [TagSpending]
        let upcoming: [UpcomingRecurringWidget.UpcomingRule]
        let comparison: SpendingComparison

        init(month: DateInterval, window: [Expense], rules: [RecurringExpenseRule], scheduled: [Expense],
             referenceDate: Date, currencyCode: String) {
            let isCurrent = (month.start..<month.end).contains(referenceDate)
            calendar = SpendingCalendarMonth(month: month.start, expenses: window, recurringRules: rules,
                                             now: referenceDate, existingRecurringExpenses: scheduled)
            let expenses = calendar.recordedExpenses
            recentExpenses = isCurrent ? Array(expenses.prefix(5)) : []
            totals = SpendingTotals(expenses)
            tags = TagSpending.ranked(in: expenses, limit: 3)
            upcoming = isCurrent ? rules.compactMap { UpcomingRecurringWidget.UpcomingRule($0) }
                .sorted { $0.date < $1.date } : []
            comparison = SpendingComparison(month: month.start, expenses: window, currencyCode: currencyCode)
        }
    }

    var body: some View {
        let cards = Cards(month: month, window: comparisonWindow, rules: recurringRules,
                          scheduled: scheduledExpenses, referenceDate: referenceDate, currencyCode: config.ledgerCurrencyCode)
        let widgets = config.dashboardWidgetOrder.filter { id in
            switch id {
            case .thisWeek: !cards.calendar.week.isEmpty
            case .mostSpentTags: !cards.tags.isEmpty
            case .upcomingRecurring: !cards.upcoming.isEmpty
            case .recentExpenses: !cards.recentExpenses.isEmpty
            default: true
            }
        }

        GeometryReader { geometry in
            // Two 340-point cards, a 16-point gutter and 20-point margins.
            let wide = geometry.size.width >= 2 * 340 + 16 + 40
            let columns = wide ? 2 : 1
            let cardWidth = max(0, wide ? (geometry.size.width - 56) / 2 : geometry.size.width - 32)
            let rowSpacing: CGFloat = wide ? 16 : 12
            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        MonthlyOverviewHeader(month: month.start, totalSpent: cards.totals.total)
                            .padding(.top, geometry.safeAreaInsets.top)

                        SpendingComparisonLink(comparison: cards.comparison)
                            .frame(maxWidth: wide ? 560 : cardWidth)
                    }
                    .padding(.bottom, rowSpacing)
                    .background { DaylightBackground() }

                    Grid(horizontalSpacing: 16, verticalSpacing: rowSpacing) {
                        ForEach(Array(stride(from: 0, to: widgets.count, by: columns)), id: \.self) { index in
                            GridRow {
                                ForEach(widgets[index...].prefix(columns)) { id in
                                    card(id, cards: cards)
                                        .frame(width: cardWidth)
                                        .accessibilityElement(children: .contain)
                                        .accessibilityIdentifier("dashboard-widget-\(id.rawValue)")
                                }
                            }
                        }
                    }
                    .padding(.bottom, 16)
                }
            }
            .ignoresSafeArea(.container, edges: .top)
            .scrollEdgeEffectHidden(isAtTop, for: .top)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y <= -geometry.contentInsets.top
            } action: { _, atTop in
                isAtTop = atTop
            }
        }
    }

    private func card(_ id: DashboardWidget, cards: Cards) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            widget(id, cards: cards)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.cardBackground, in: .rect(cornerRadius: DashboardCardStyle.cornerRadius))
    }

    @ViewBuilder
    private func widget(_ id: DashboardWidget, cards: Cards) -> some View {
        switch id {
        case .categories:
            CategoryUtilizationWidget(month: month.start, totals: cards.totals)
        case .thisWeek:
            ThisWeekWidget(days: cards.calendar.week)
        case .expenseCalendar:
            ExpenseCalendarWidget(month: cards.calendar)
        case .mostSpentTags:
            Section {
                TopSpendingBreakdown(rows: cards.tags, accentColor: .sage)
            } header: {
                DashboardCardHeader(title: DashboardWidget.mostSpentTags.title)
            }
        case .upcomingRecurring:
            UpcomingRecurringWidget(upcoming: cards.upcoming)
        case .recentExpenses:
            RecentExpensesDashboardWidget(recentExpenses: cards.recentExpenses, selectedMonth: month.start)
        case .spendingTrends:
            SpendingTrendsWidget(month: month)
        }
    }
}

#Preview { DashboardView().environmentInjection() }
#Preview("Empty State") { DashboardView().environmentInjection(empty: true) }
