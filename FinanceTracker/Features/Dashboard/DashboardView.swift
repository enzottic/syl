//
//  DashboardView.swift
//  FinanceTracker
//
//  Created by Enzo on 7/12/26.
//
import SwiftUI
import SwiftData
import SageKit

struct DashboardView: View {
    @Environment(AppRouter.self) var appRouter
    @Environment(AppConfiguration.self) var config
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var selectedMonth: Date = .now

    /// Below this, two columns squeeze the overview's gauge and category list
    /// side by side, so narrower regular-width windows keep one column.
    private static let minimumTwoColumnWidth: CGFloat = 900

    private var isCurrentMonth: Bool {
        Calendar.current.isDate(selectedMonth, equalTo: .now, toGranularity: .month)
    }

    var body: some View {
        @Bindable var appRouter = appRouter
        NavigationStack(path: $appRouter.homePath) {
            DashboardVisibleWidgets(selectedMonth: selectedMonth, order: config.dashboardWidgetOrder) { widgets in
                GeometryReader { geometry in
                    let style: DashboardLayoutStyle =
                        horizontalSizeClass == .regular && geometry.size.width >= Self.minimumTwoColumnWidth
                            ? .twoColumn : .singleColumn
                    ScrollView {
                        Group {
                            switch style {
                            case .singleColumn: singleColumn(widgets)
                            case .twoColumn: twoColumn(widgets)
                            }
                        }
                        .padding(.horizontal, style == .twoColumn ? 20 : 16)
                        .padding(.top, 8)
                        .padding(.bottom, 24)
                    }
                    .environment(\.dashboardLayoutStyle, style)
                }
            }
            .navigationTitle(selectedMonth.formatted(.dateTime.month(.wide).year()))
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
                    isNextDisabled: isCurrentMonth
                )
            }
            .detailRouteDestinations()
        }
    }

    private func singleColumn(_ widgets: [DashboardWidgetID]) -> some View {
        LazyVStack(spacing: 20) {
            ForEach(widgets) { id in
                widget(id)
            }
        }
    }

    /// Splits the user's order into columns: summaries on the left, lists on
    /// the right. The overview and categories share one card.
    private func twoColumn(_ widgets: [DashboardWidgetID]) -> some View {
        let leading: Set<DashboardWidgetID> = [.monthlyOverview, .categories, .expenseCalendar]
        let combinesOverview = widgets.contains(.monthlyOverview) && widgets.contains(.categories)
        let leadingWidgets = widgets.filter {
            leading.contains($0) && !(combinesOverview && $0 == .categories)
        }

        return HStack(alignment: .top, spacing: 20) {
            VStack(spacing: 20) {
                ForEach(leadingWidgets) { id in
                    if combinesOverview && id == .monthlyOverview {
                        overviewWithCategories
                    } else {
                        widget(id)
                    }
                }
            }
            .frame(maxWidth: .infinity)

            VStack(spacing: 20) {
                ForEach(widgets.filter { !leading.contains($0) }) { id in
                    widget(id)
                }
            }
            .frame(minWidth: 300, maxWidth: 400)
        }
    }

    private var overviewWithCategories: some View {
        HStack(alignment: .center, spacing: 24) {
            MonthlyOverviewWidget(selectedMonth: selectedMonth)
                .frame(maxWidth: 240)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("dashboard-widget-\(DashboardWidgetID.monthlyOverview.rawValue)")
            Divider()
            CategoryUtilizationWidget(selectedMonth: selectedMonth)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("dashboard-widget-\(DashboardWidgetID.categories.rawValue)")
        }
        .dashboardCard(verticalPadding: 20)
    }

    @ViewBuilder
    private func widget(_ id: DashboardWidgetID) -> some View {
        Group {
            switch id {
            case .monthlyOverview:
                MonthlyOverviewWidget(selectedMonth: selectedMonth)
                    .dashboardCard(verticalPadding: 20)
            case .categories:
                DashboardSection(title: id.title, isRowList: true) {
                    CategoryUtilizationWidget(selectedMonth: selectedMonth)
                }
            case .expenseCalendar:
                DashboardSection(title: id.title) {
                    ExpenseCalendarWidget(selectedMonth: selectedMonth)
                }
            case .mostSpentTags:
                DashboardSection(title: id.title, isRowList: true) {
                    MostSpentTagsWidget(selectedMonth: selectedMonth)
                }
            case .upcomingRecurring:
                DashboardSection(title: id.title, isRowList: true) {
                    UpcomingRecurringWidget()
                }
            case .recentExpenses:
                DashboardSection(title: id.title, isRowList: true) {
                    Button("Show All") {
                        appRouter.showExpenses(for: selectedMonth)
                    }
                    .accessibilityIdentifier("show-all-expenses-button")
                } content: {
                    RecentExpensesDashboardWidget(selectedMonth: selectedMonth)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard-widget-\(id.rawValue)")
    }
}

#Preview {
    DashboardView()
        .environmentInjection()
}

#Preview("Empty State") {
    DashboardView()
        .environmentInjection(empty: true)
}
