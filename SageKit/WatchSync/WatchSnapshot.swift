import Foundation
import SwiftUI

public struct WatchSnapshot: Codable, Identifiable {
    public static let applicationContextKey = "snapshot"

    public let generatedAt: Date
    
    public let monthStart: Date
    public let monthEnd: Date
    public let timeZoneIdentifier: String
    public let currencyCode: String
   
    public let totalSpent: Double
    public let monthlyBudget: Double
    public let categories: [WatchCategorySnapshot]
    
    public let daysInMonth: Int
    public let spendingPoints: [WatchSpendingPoint]
    public let recentDailySpending: [WatchDailySpending]?
    public let week: [WatchDaySnapshot]?
    public let upcoming: [WatchExpenseSnapshot]?
    
    public var id: Date { generatedAt }
    
    public init(
        generatedAt: Date,
        monthStart: Date,
        monthEnd: Date,
        timeZoneIdentifier: String,
        currencyCode: String,
        totalSpent: Double,
        monthlyBudget: Double,
        categories: [WatchCategorySnapshot],
        daysInMonth: Int,
        spendingPoints: [WatchSpendingPoint],
        recentDailySpending: [WatchDailySpending]? = nil,
        week: [WatchDaySnapshot]? = nil,
        upcoming: [WatchExpenseSnapshot]? = nil
    ) {
        self.generatedAt = generatedAt
        self.monthStart = monthStart
        self.monthEnd = monthEnd
        self.timeZoneIdentifier = timeZoneIdentifier
        self.currencyCode = currencyCode
        self.totalSpent = totalSpent
        self.monthlyBudget = monthlyBudget
        self.categories = categories
        self.daysInMonth = daysInMonth
        self.spendingPoints = spendingPoints
        self.recentDailySpending = recentDailySpending
        self.week = week
        self.upcoming = upcoming
    }
}

public struct WatchExpenseSnapshot: Codable, Identifiable {
    public let id: String
    public let name: String
    public let amount: Double
    public let categoryName: String
    public let date: Date
    public let symbolName: String?
    public let emoji: String?
    public let color: SnapshotColor
    public let isUpcoming: Bool

    public init(id: String, name: String, amount: Double, categoryName: String, date: Date,
                symbolName: String?, emoji: String?, color: SnapshotColor, isUpcoming: Bool) {
        self.id = id
        self.name = name
        self.amount = amount
        self.categoryName = categoryName
        self.date = date
        self.symbolName = symbolName
        self.emoji = emoji
        self.color = color
        self.isUpcoming = isUpcoming
    }
}

public struct WatchDaySnapshot: Codable, Identifiable {
    // WatchConnectivity rejects large application contexts, so a busy day sends only its latest expenses.
    public static let expenseLimit = 8

    public let date: Date
    public let amount: Double
    public let expenses: [WatchExpenseSnapshot]
    public let hiddenExpenseCount: Int
    public var id: Date { date }

    public init(date: Date, amount: Double, expenses: [WatchExpenseSnapshot]) {
        self.date = date
        self.amount = amount
        self.expenses = Array(expenses.prefix(Self.expenseLimit))
        hiddenExpenseCount = max(0, expenses.count - Self.expenseLimit)
    }
}

public struct WatchDailySpending: Codable, Identifiable {
    public let date: Date
    public let amount: Double
    public var id: Date { date }

    public init(date: Date, amount: Double) {
        self.date = date
        self.amount = amount
    }
}

extension WatchSnapshot {
    public var reportingCalendar: Calendar {
        var calendar = Calendar.current
        calendar.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .current
        return calendar
    }

    public var monthLabel: String {
        monthStart.formatted(Date.FormatStyle(calendar: reportingCalendar, timeZone: reportingCalendar.timeZone)
            .month(.wide).year())
    }

    /// Newer data wins, except over a snapshot from an iPhone whose clock was ahead.
    public func shouldYield(to other: WatchSnapshot, at now: Date = .now) -> Bool {
        other.generatedAt >= generatedAt || generatedAt > now
    }

    public func isStale(at date: Date) -> Bool {
        date >= monthEnd || date.timeIntervalSince(generatedAt) >= 86_400
    }

    /// How far through the reporting month `date` is, from 0 to 1, or nil outside the month.
    public func monthProgress(at date: Date) -> Double? {
        guard date >= monthStart, date < monthEnd else { return nil }
        return date.timeIntervalSince(monthStart) / monthEnd.timeIntervalSince(monthStart)
    }

    public func isInWeek(_ date: Date) -> Bool {
        week?.contains { reportingCalendar.isDate($0.date, inSameDayAs: date) } == true
    }

    /// A delivered snapshot can be days old, so leave out bills that have since come due.
    public func upcoming(at date: Date) -> [WatchExpenseSnapshot] {
        let today = reportingCalendar.startOfDay(for: date)
        return (upcoming ?? []).filter { $0.date >= today }
    }

    // Older delivered snapshots contain only this month's cumulative points.
    public var recentDays: [WatchDailySpending] {
        if let recentDailySpending { return recentDailySpending }
        var previous = 0.0
        return Array(spendingPoints.map { point in
            let amount = point.cumulativeSpent - previous
            previous = point.cumulativeSpent
            return WatchDailySpending(
                date: reportingCalendar.date(byAdding: .day, value: point.day - 1, to: monthStart) ?? monthStart,
                amount: amount
            )
        }.suffix(7))
    }
}

public struct WatchCategorySnapshot: Codable, Identifiable {
    public let categoryName: String
    public let totalSpent: Double
    public let monthlyBudget: Double
    public let color: SnapshotColor
    public let spendingPoints: [WatchSpendingPoint]
    
    public var id: String { categoryName }
    
    public init(
        categoryName: String,
        totalSpent: Double,
        monthlyBudget: Double,
        color: SnapshotColor,
        spendingPoints: [WatchSpendingPoint]
    ) {
        self.categoryName = categoryName
        self.totalSpent = totalSpent
        self.monthlyBudget = monthlyBudget
        self.color = color
        self.spendingPoints = spendingPoints
    }
}

public struct SnapshotColor: Codable, Equatable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let opacity: Double
}

extension SnapshotColor {
    public init(_ color: Color, environment: EnvironmentValues) {
        let resolved = color.resolve(in: environment)
        
        self.init(
            red: Double(resolved.red),
            green: Double(resolved.green),
            blue: Double(resolved.blue),
            opacity: Double(resolved.opacity)
        )
    }
    
    public var color: Color {
        Color(
            .sRGB,
            red: red,
            green: green,
            blue: blue,
            opacity: opacity
        )
    }
}

public struct WatchSpendingPoint: Codable, Identifiable {
    public let day: Int
    public let cumulativeSpent: Double
    
    public var id: Int { day }
    
    public init(day: Int, cumulativeSpent: Double) {
        self.day = day
        self.cumulativeSpent = cumulativeSpent
    }
}

extension WatchSnapshot {
    public static var preview: WatchSnapshot {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let monthStart = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1))!
        let monthEnd = calendar.date(byAdding: .month, value: 1, to: monthStart)!
        let generatedAt = calendar.date(byAdding: .day, value: 10, to: monthStart)!
        var environment = EnvironmentValues()
        environment.colorScheme = .dark

        let needs = Color(red: 91/255, green: 132/255, blue: 166/255)
        let wants = Color(red: 243/255, green: 156/255, blue: 49/255)
        let savings = Color(red: 191/255, green: 119/255, blue: 183/255)

        // Daily amounts in cents keep the fixture's category and overall totals consistent.
        let samples: [(name: String, budget: Double, color: Color, dailyCents: [Int])] = [
            ("Needs", 3800, needs, [150000, 0, 8245, 0, 4500, 0, 12680, 0, 0, 5620, 0]),
            ("Wants", 2280, wants, [0, 1875, 0, 4299, 0, 6500, 0, -1200, 2499, 0, 7950]),
            ("Savings", 1520, savings, [60000, 0, 0, 0, 0, 0, 0, 0, 0, 60000, 0])
        ]
        let categories = samples.map { sample in
            var cumulativeCents = 0
            let points = sample.dailyCents.enumerated().map { index, cents in
                cumulativeCents += cents
                return WatchSpendingPoint(day: index + 1, cumulativeSpent: Double(cumulativeCents) / 100)
            }
            return WatchCategorySnapshot(
                categoryName: sample.name,
                totalSpent: points.last?.cumulativeSpent ?? 0,
                monthlyBudget: sample.budget,
                color: SnapshotColor(sample.color, environment: environment),
                spendingPoints: points
            )
        }
        var cumulativeCents = 0
        let points = samples[0].dailyCents.indices.map { index in
            cumulativeCents += samples.reduce(0) { $0 + $1.dailyCents[index] }
            return WatchSpendingPoint(day: index + 1, cumulativeSpent: Double(cumulativeCents) / 100)
        }

        func expense(_ name: String, _ amount: Double, _ category: String, _ color: Color,
                     _ symbol: String, day: Int, upcoming: Bool = false) -> WatchExpenseSnapshot {
            WatchExpenseSnapshot(
                id: "\(name)-\(day)", name: name, amount: amount, categoryName: category,
                date: calendar.date(byAdding: .day, value: day - 1, to: monthStart)!,
                symbolName: symbol, emoji: nil, color: SnapshotColor(color, environment: environment), isUpcoming: upcoming
            )
        }
        let weekExpenses = [
            expense("Concert", 65, "Wants", wants, "music.note", day: 6),
            expense("Groceries", 126.80, "Needs", needs, "cart", day: 7),
            expense("Returned book", -12, "Wants", wants, "book", day: 8),
            expense("Lunch", 24.99, "Wants", wants, "fork.knife", day: 9),
            expense("Emergency fund", 600, "Savings", savings, "leaf", day: 10),
            expense("Pharmacy", 56.20, "Needs", needs, "cross.case", day: 10),
            expense("Dinner", 52, "Wants", wants, "fork.knife", day: 11),
            expense("Records", 27.50, "Wants", wants, "opticaldisc", day: 11)
        ]
        let week = (6...12).map { day in
            let date = calendar.date(byAdding: .day, value: day - 1, to: monthStart)!
            let expenses = weekExpenses.filter { $0.date == date }
            return WatchDaySnapshot(date: date, amount: expenses.reduce(0) { $0 + $1.amount }, expenses: expenses)
        }

        return WatchSnapshot(
            generatedAt: generatedAt,
            monthStart: monthStart,
            monthEnd: monthEnd,
            timeZoneIdentifier: calendar.timeZone.identifier,
            currencyCode: "USD",
            totalSpent: points.last?.cumulativeSpent ?? 0,
            monthlyBudget: samples.reduce(0) { $0 + $1.budget },
            categories: categories,
            daysInMonth: 30,
            spendingPoints: points,
            week: week,
            upcoming: [
                expense("Internet", 65, "Needs", needs, "wifi", day: 14, upcoming: true),
                expense("Gym", 40, "Wants", wants, "dumbbell", day: 15, upcoming: true),
                expense("Phone", 45, "Needs", needs, "iphone", day: 18, upcoming: true)
            ]
        )
    }
}
