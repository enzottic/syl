import SwiftUI
import SwiftData
import SageKit

struct DashboardView: View {
    @Environment(AppRouter.self) private var appRouter
    @Environment(\.relativeDateReference) private var referenceDate
    @State private var selectedMonth = Date.now

    var body: some View {
        @Bindable var appRouter = appRouter
        NavigationStack(path: $appRouter.homePath) {
            DashboardWidgets(month: selectedMonth, isCurrent: isCurrent)
                .navigationTitle(selectedMonth.formatted(.dateTime.month(.wide).year()))
                .scrollContentBackground(.hidden)
                .background(.sageBackground)
                .gradientBackground()
                .toolbar {
                    SageToolbar(
                        onPrevious: {
                            selectedMonth = Calendar.current.date(byAdding: .month, value: -1, to: selectedMonth) ?? selectedMonth
                        },
                        onNext: {
                            selectedMonth = Calendar.current.date(byAdding: .month, value: 1, to: selectedMonth) ?? selectedMonth
                        },
                        onAdd: { appRouter.presentSheet(.addExpense(nil)) },
                        isNextDisabled: isCurrent
                    )
                }
                .detailRouteDestinations()
        }
    }

    private var isCurrent: Bool {
        Calendar.current.isDate(selectedMonth, equalTo: referenceDate, toGranularity: .month)
    }

}

private struct DashboardWidgets: View {
    @Environment(AppConfiguration.self) private var config
    @Query private var comparisonWindow: [Expense]
    @Query private var recurringRules: [RecurringExpenseRule]
    @Query private var scheduledExpenses: [Expense]
    let month: Date
    let isCurrent: Bool

    init(month: Date, isCurrent: Bool) {
        let calendar = Calendar.current
        let interval = calendar.dateInterval(of: .month, for: month)!
        let previous = calendar.date(byAdding: .month, value: -1, to: interval.start)!
        self.month = interval.start
        self.isCurrent = isCurrent
        _comparisonWindow = Query(ExpenseFetchDescriptors.range(start: previous, end: interval.end))
        // A moved expense still occupies its original scheduled date.
        _scheduledExpenses = Query(ExpenseFetchDescriptors.recurringScheduled(in: month))
    }

    private struct Cards {
        let expenses: [Expense]
        let totals: SpendingTotals
        let tags: [TagSpending]
        let upcoming: [UpcomingRecurringWidget.UpcomingRule]
        let change: Double?

        init(month: Date, window: [Expense], rules: [RecurringExpenseRule], isCurrent: Bool) {
            // The query is newest first. Budgets count future entries; the trend is as of now.
            expenses = Array(window.prefix { $0.date >= month })
            totals = SpendingTotals(expenses)
            tags = TagSpending.ranked(in: expenses, limit: 3)
            upcoming = isCurrent ? rules.compactMap { UpcomingRecurringWidget.UpcomingRule($0) }
                .sorted { $0.date < $1.date } : []
            change = SpendingMonthSummary(month: month, expenses: window).change
        }
    }

    var body: some View {
        let cards = Cards(month: month, window: comparisonWindow, rules: recurringRules, isCurrent: isCurrent)
        let widgets = config.dashboardWidgetOrder.filter { id in
            switch id {
            case .mostSpentTags: !cards.tags.isEmpty
            case .upcomingRecurring: !cards.upcoming.isEmpty
            case .recentExpenses: isCurrent && !cards.expenses.isEmpty
            default: true
            }
        }

        GeometryReader { geometry in
            // Two 340-point cards, a 16-point gutter and 20-point margins.
            if geometry.size.width >= 2 * 340 + 16 + 40 {
                ScrollView {
                    Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                        ForEach(Array(stride(from: 0, to: widgets.count, by: 2)), id: \.self) { index in
                            GridRow {
                                ForEach(widgets[index...].prefix(2)) { id in
                                    gridCard(id, cards: cards)
                                        .frame(width: (geometry.size.width - 56) / 2)
                                        .accessibilityElement(children: .contain)
                                        .accessibilityIdentifier("dashboard-widget-\(id.rawValue)")
                                }
                            }
                        }
                    }
                    .buttonStyle(.borderless)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
            } else {
                List(widgets) { id in
                    widget(id, cards: cards, grid: false)
                }
                .listSectionSpacing(12)
            }
        }
    }

    @ViewBuilder
    private func gridCard(_ id: DashboardWidgetID, cards: Cards) -> some View {
        if id == .categories {
            widget(id, cards: cards, grid: true)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                widget(id, cards: cards, grid: true)
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: id == .monthlyOverview ? .center : .topLeading)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
        }
    }

    @ViewBuilder
    private func widget(_ id: DashboardWidgetID, cards: Cards, grid: Bool) -> some View {
        switch id {
        case .monthlyOverview:
            MonthlyOverviewWidget(totalSpent: cards.totals.total, change: cards.change)
        case .expenseCalendar:
            ExpenseCalendarWidget(selectedMonth: month, expenses: cards.expenses, recurringRules: recurringRules,
                                  existingRecurringExpenses: scheduledExpenses)
        case .mostSpentTags:
            Section {
                TopSpendingBreakdown(rows: cards.tags, accentColor: .sage)
            } header: {
                Text("Top Tags").font(.subheadline.weight(.semibold))
            }
        case .upcomingRecurring:
            UpcomingRecurringWidget(upcoming: cards.upcoming)
        case .recentExpenses:
            RecentExpensesDashboardWidget(recentExpenses: Array(cards.expenses.prefix(5)), selectedMonth: month, embedsList: grid)
        case .categories:
            CategoryUtilizationWidget(month: month, totals: cards.totals, grid: grid)
        }
    }
}

#Preview { DashboardView().environmentInjection() }
#Preview("Empty State") { DashboardView().environmentInjection(empty: true) }
