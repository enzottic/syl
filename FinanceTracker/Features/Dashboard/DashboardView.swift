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
            // Wrapper around the whole dashboard.
            // When selectedMonth changes all the SwiftData queries in MonthlyDashboard refresh
            MonthlyDashboard(month: selectedMonth, referenceDate: referenceDate)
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

private struct MonthlyDashboard: View {
    @Environment(AppConfiguration.self) private var config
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

    var body: some View {
        let isCurrent = (month.start..<month.end).contains(referenceDate)
        let calendar = SpendingCalendarMonth(month: month.start, expenses: comparisonWindow, recurringRules: recurringRules, now: referenceDate, existingRecurringExpenses: scheduledExpenses)
        let expenses = calendar.recordedExpenses
        let totals = SpendingTotals(expenses)
        let tags = TagSpending.ranked(in: expenses, limit: 3)
        let recentExpenses = isCurrent ? Array(expenses.prefix(5)) : []
        let upcoming = isCurrent ? recurringRules.compactMap { UpcomingRecurringWidget.UpcomingRule($0) }
            .sorted { $0.date < $1.date } : []
        let comparison = SpendingComparison(month: month.start, expenses: comparisonWindow, currencyCode: config.ledgerCurrencyCode)

        let widgets = config.dashboardWidgetOrder.filter { widget in
            switch widget {
            case .thisWeek: !calendar.week.isEmpty
            case .mostSpentTags: !tags.isEmpty
            case .upcomingRecurring: !upcoming.isEmpty
            case .recentExpenses: !recentExpenses.isEmpty
            default: true
            }
        }

        DashboardScrollView(widgets: widgets) { widget in
            switch widget {
            case .categories:
                CategoryUtilizationWidget(month: month.start, totals: totals)
            case .thisWeek:
                ThisWeekWidget(days: calendar.week)
            case .expenseCalendar:
                ExpenseCalendarWidget(month: calendar)
            case .mostSpentTags:
                DashboardCardHeader(widget)
                VStack(spacing: 0) {
                    ForEach(tags) { tag in
                        DashboardValueRow(
                            name: tag.label, amount: tag.amount,
                            glyph: tag.glyph ?? .symbol("tag"),
                            color: tag.tintColor ?? .sageTint
                        )
                    }
                }
            case .upcomingRecurring:
                UpcomingRecurringWidget(upcoming: upcoming)
            case .recentExpenses:
                RecentExpensesDashboardWidget(recentExpenses: recentExpenses, selectedMonth: month.start)
            case .spendingTrends:
                SpendingTrendsWidget(month: month)
            }
        } header: {
            MonthlyOverviewHeader(month: month.start, totalSpent: totals.total)
        } comparison: {
            SpendingComparisonLink(comparison: comparison)
        }
    }
}

private struct DashboardScrollView<Content: View, Header: View, Comparison: View>: View {
    @State private var isAtTop = true
    let widgets: [DashboardWidget]
    @ViewBuilder var content: (DashboardWidget) -> Content
    @ViewBuilder var header: Header
    @ViewBuilder var comparison: Comparison

    var body: some View {
        GeometryReader { geometry in
            let spacing = DashboardCardStyle.spacing
            let pairedWidth = (geometry.size.width - 2 * 20 - spacing) / 2
            let wide = pairedWidth >= 340
            let columns = wide ? 2 : 1
            let cardWidth = wide ? pairedWidth : max(0, geometry.size.width - 2 * DashboardCardStyle.inset)
            let rows = stride(from: 0, to: widgets.count, by: columns).map { start in
                widgets[start...].prefix(columns)
            }

            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        header
                            .padding(.top, geometry.safeAreaInsets.top)

                        comparison
                            .frame(maxWidth: wide ? 560 : cardWidth)
                    }
                    .padding(.bottom, spacing)
                    .background { DaylightBackground() }

                    Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
                        ForEach(rows, id: \.startIndex) { row in
                            GridRow {
                                ForEach(row) { widget in
                                    VStack(alignment: .leading, spacing: spacing) {
                                        content(widget)
                                    }
                                    .padding(DashboardCardStyle.inset)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                    .background(.cardBackground, in: .rect(cornerRadius: DashboardCardStyle.cornerRadius))
                                    .frame(width: cardWidth)
                                    .accessibilityElement(children: .contain)
                                    .accessibilityIdentifier("dashboard-widget-\(widget.rawValue)")
                                }
                            }
                        }
                    }
                    .fontDesign(.rounded)
                    .foregroundStyle(DashboardCardStyle.label)
                    .tint(.sageTint)
                    .padding(.bottom, DashboardCardStyle.inset)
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
}

#Preview { DashboardView().environmentInjection() }
#Preview("Empty State") { DashboardView().environmentInjection(empty: true) }
