import SwiftUI
import SwiftData
import SageKit

@MainActor
enum WatchSnapshotBuilder {
    static func makeSnapshot(container: ModelContainer, configuration: AppConfiguration) throws -> WatchSnapshot? {
        try makeSnapshot(
            container: container,
            categoryColors: configuration.categoryColors,
            currencyCode: configuration.ledgerCurrencyCode,
            budget: configuration.budget,
            colorSource: configuration.expenseColorSource
        )
    }

    /// Returns nil when the calendar can't describe the current month.
    static func makeSnapshot(
        container: ModelContainer,
        categoryColors colors: CategoryColors,
        currencyCode: String,
        budget: MonthlyBudget,
        colorSource: ExpenseColorSource = .category,
        generatedAt: Date = .now,
        calendar: Calendar = .current
    ) throws -> WatchSnapshot? {
        guard let month = calendar.dateInterval(of: .month, for: generatedAt),
              let daysInMonth = calendar.range(of: .day, in: .month, for: generatedAt),
              let week = calendar.dateInterval(of: .weekOfYear, for: generatedAt),
              let sixDaysAgo = calendar.date(byAdding: .day, value: -6, to: generatedAt) else {
            return nil
        }
        let recentStart = calendar.startOfDay(for: sixDaysAgo)
        
        // Only send committed data, including writes made outside the main context.
        let reader = ModelContext(container)
        let expenses = try reader.fetch(
            ExpenseFetchDescriptors.range(start: min(month.start, recentStart), end: max(month.end, week.end))
        )
        let rules = try reader.fetch(FetchDescriptor<RecurringExpenseRule>())
        let scheduled = try reader.fetch(ExpenseFetchDescriptors.recurringScheduled(in: week))
        
        let summary = SpendingMonthSummary(month: month.start, expenses: expenses, now: generatedAt, calendar: calendar)
        // Like the iPhone's totals, these include expenses dated later this month. The chart stops at today.
        let totals = SpendingTotals(expenses.filter { $0.date >= month.start && $0.date < month.end })
        let dailyTotals = Dictionary(grouping: expenses.filter { $0.date <= generatedAt }) {
            calendar.startOfDay(for: $0.date)
        }.mapValues { $0.reduce(0) { $0 + $1.amount } }
        let recentDays = (0..<7).compactMap { offset -> WatchDailySpending? in
            guard let day = calendar.date(byAdding: .day, value: offset, to: recentStart) else { return nil }
            // Where clocks change at midnight, a day can start at 1 AM.
            let date = calendar.startOfDay(for: day)
            return WatchDailySpending(date: date, amount: dailyTotals[date] ?? 0)
        }
        
        // Resolve adaptive colors for the Watch, independently of the iPhone's appearance.
        var environment = EnvironmentValues()
        environment.colorScheme = .dark
        let categories = ExpenseCategory.allCases.map { category in
            let points = (summary.categoryDays[category] ?? []).map {
                WatchSpendingPoint(
                    day: $0.day,
                    cumulativeSpent: $0.total
                )
            }
            
            return WatchCategorySnapshot(
                categoryName: category.rawValue,
                totalSpent: totals[category],
                monthlyBudget: budget.amount(for: category),
                color: SnapshotColor(
                    colors.color(for: category),
                    environment: environment
                ),
                spendingPoints: points
            )
        }

        func snapshot(id: String, name: String, amount: Double, category: ExpenseCategory,
                      tags: [ExpenseTag], date: Date, isUpcoming: Bool) -> WatchExpenseSnapshot {
            let tag = tags.first { !$0.isDeleted }
            let color = (colorSource == .tag ? tag?.color : nil) ?? colors.color(for: category)
            return WatchExpenseSnapshot(
                id: id, name: name, amount: amount, categoryName: category.rawValue, date: date,
                symbolName: tag == nil ? category.symbolName : tag?.symbolName, emoji: tag?.emoji,
                color: SnapshotColor(color, environment: environment), isUpcoming: isUpcoming
            )
        }
        func snapshot(_ rule: RecurringExpenseRule, id: String, date: Date) -> WatchExpenseSnapshot {
            let tags = (rule.tags?.isEmpty == false ? rule.tags : rule.tag.map { [$0] }) ?? []
            return snapshot(id: id, name: rule.name, amount: rule.amount, category: rule.category,
                            tags: tags, date: date, isUpcoming: true)
        }

        let days = SpendingCalendarMonth(
            month: month.start, expenses: expenses, recurringRules: rules, now: generatedAt,
            existingRecurringExpenses: scheduled, calendar: calendar
        ).week.map { day in
            WatchDaySnapshot(
                date: day.date, amount: day.amount,
                expenses: day.upcomingExpenses.map { snapshot($0.rule, id: $0.id, date: $0.date) }
                    + day.expenses.reversed().map {
                        snapshot(id: $0.id.uuidString, name: $0.name, amount: $0.amount, category: $0.category,
                                 tags: $0.tags ?? [], date: $0.date, isUpcoming: false)
                    }
            )
        }
        let upcoming = UpcomingRecurringRule.sorted(rules, asOf: generatedAt, calendar: calendar).prefix(5).map {
            snapshot($0.rule, id: $0.rule.id.uuidString, date: $0.date)
        }

        return WatchSnapshot(
            generatedAt: generatedAt,
            monthStart: month.start,
            monthEnd: month.end,
            timeZoneIdentifier: calendar.timeZone.identifier,
            currencyCode: currencyCode,
            totalSpent: totals.total,
            monthlyBudget: Double(budget.income),
            categories: categories,
            daysInMonth: daysInMonth.count,
            spendingPoints: summary.days.map {
                WatchSpendingPoint(day: $0.day, cumulativeSpent: $0.total)
            },
            recentDailySpending: recentDays,
            week: days,
            upcoming: upcoming
        )
    }
}
