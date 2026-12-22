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
            MonthlyDashboard(selectedMonth: $selectedMonth, referenceDate: referenceDate)
                .navigationTitle(horizontalSizeClass == .regular ? "" : selectedMonth.formatted(.dateTime.month(.wide).year()))
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.hidden, for: .navigationBar)
                .background(.sageBackground)
                .toolbar {
                    if horizontalSizeClass != .regular {
                        ToolbarItem(placement: .title) {
                            MonthPickerButton(month: $selectedMonth, allowsFutureMonths: false)
                                .accessibilityIdentifier("dashboard-month-picker")
                        }
                    }
                    SageToolbar(month: $selectedMonth, isNextDisabled: isCurrent)
                    #if os(macOS)
                    // The dashboard scrolls under the toolbar, so keep the add button clear of its scroll bar.
                    // Padding the button would stretch its background instead.
                    ToolbarItem(placement: .topBarTrailing) {
                        Color.clear
                            .frame(width: 1, height: 1)
                            .accessibilityHidden(true)
                    }
                    .sharedBackgroundVisibility(.hidden)
                    #endif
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
    @Binding var selectedMonth: Date
    let month: DateInterval
    let referenceDate: Date

    init(selectedMonth: Binding<Date>, referenceDate: Date) {
        _selectedMonth = selectedMonth
        let month = selectedMonth.wrappedValue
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
        let upcoming = isCurrent ? UpcomingRecurringRule.sorted(recurringRules, asOf: referenceDate) : []
        let comparison = SpendingComparison(month: month.start, expenses: comparisonWindow, currencyCode: config.ledgerCurrencyCode)

        let widgets = config.dashboardWidgetOrder.filter { widget in
            switch widget {
            case .thisWeek: !calendar.week.isEmpty
            case .mostSpentTags: !tags.isEmpty
            case .upcomingRecurring: !upcoming.isEmpty
            case .recentExpenses: isCurrent && !expenses.isEmpty
            default: true
            }
        }

        DashboardScrollView(widgets: widgets) { widget, neighborBottom in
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
                RecentExpensesDashboardWidget(recentExpenses: expenses, selectedMonth: month.start,
                                              neighborBottom: neighborBottom)
            case .spendingTrends:
                SpendingTrendsWidget(month: month)
            }
        } header: {
            MonthlyOverviewHeader(month: $selectedMonth, totalSpent: totals.total)
        } comparison: {
            SpendingComparisonLink(comparison: comparison)
        }
    }
}

private struct DashboardScrollView<Content: View, Header: View, Comparison: View>: View {
    @State private var isAtTop = true
    @State private var frames: [DashboardWidget: CGRect] = [:]
    let widgets: [DashboardWidget]
    @ViewBuilder var content: (DashboardWidget, CGFloat?) -> Content
    @ViewBuilder var header: Header
    @ViewBuilder var comparison: Comparison

    // Only fit extra rows against a card already beside the list. Cards below
    // it move as the list grows and must not feed back into its height.
    private var neighborBottom: CGFloat? {
        guard let recent = frames[.recentExpenses] else { return nil }
        return widgets.compactMap { frames[$0] }
            .filter { $0.minX != recent.minX && $0.minY <= recent.minY }
            .map(\.maxY).max()
    }

    var body: some View {
        GeometryReader { geometry in
            let spacing = DashboardCardStyle.spacing
            let pairedWidth = (geometry.size.width - 2 * 20 - spacing) / 2
            let wide = pairedWidth >= 340
            let cardWidth = wide ? pairedWidth : max(0, geometry.size.width - 2 * DashboardCardStyle.inset)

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

                    DashboardLayout(wide: wide, cardWidth: cardWidth) {
                        ForEach(widgets) { widget in
                            VStack(alignment: .leading, spacing: spacing) {
                                content(widget, wide && widget == .recentExpenses ? neighborBottom : nil)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .onGeometryChange(for: CGRect.self) { proxy in
                                proxy.frame(in: .named(DashboardCardStyle.columnSpace))
                            } action: { frames[widget] = $0 }
                            .padding(DashboardCardStyle.inset)
                            .background(.cardBackground, in: .rect(cornerRadius: DashboardCardStyle.cornerRadius))
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("dashboard-widget-\(widget.rawValue)")
                        }
                    }
                    .coordinateSpace(name: DashboardCardStyle.columnSpace)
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

/// Place cards in reading order, using the first available column. Align
/// near-equal pairs rather than introducing a stagger smaller than half a row.
private struct DashboardLayout: Layout {
    let wide: Bool
    let cardWidth: CGFloat
    private let spacing = DashboardCardStyle.spacing

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let height = frames(for: subviews).map(\.maxY).max() ?? 0
        return CGSize(width: wide ? 2 * cardWidth + spacing : cardWidth, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, frames(for: subviews)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(for subviews: Subviews) -> [CGRect] {
        var frames: [CGRect] = []
        var bottoms = [CGFloat.zero, CGFloat.zero]
        for view in subviews {
            let column = wide && bottoms[1] < bottoms[0] ? 1 : 0
            let height = view.sizeThatFits(.init(width: cardWidth, height: nil)).height
            var frame = CGRect(x: CGFloat(column) * (cardWidth + spacing), y: bottoms[column],
                               width: cardWidth, height: height)
            if let last = frames.last, last.minY == frame.minY,
               abs(last.height - height) <= DashboardCardStyle.rowHeight / 2 {
                frame.size.height = max(last.height, height)
                frames[frames.count - 1].size.height = frame.height
                bottoms[1 - column] = frame.maxY + spacing
            }
            frames.append(frame)
            bottoms[column] = frame.maxY + spacing
        }
        return frames
    }
}

#Preview { DashboardView().environmentInjection() }
#Preview("Empty State") { DashboardView().environmentInjection(empty: true) }
