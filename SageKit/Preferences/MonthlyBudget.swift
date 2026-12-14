import CoreFoundation
import Foundation

/// The three legacy preference keys describe one allocation. Never combine
/// part of a new split with defaults or values from an earlier sync.
public struct MonthlyBudget: Equatable, Sendable {
    public struct Allocation: Equatable, Sendable {
        public let needs: Double
        public let wants: Double
        public let savings: Double

        public init() {
            needs = 0.5
            wants = 0.3
            savings = 0.2
        }

        public init?(needs: Double, wants: Double, savings: Double) {
            guard [needs, wants, savings].allSatisfy({ (0...1).contains($0) }),
                  abs(needs + wants + savings - 1) < 0.000001 else { return nil }
            self.needs = needs
            self.wants = wants
            self.savings = savings
        }
    }

    public var income: Int
    public var allocation: Allocation

    public init(income: Int = 0, allocation: Allocation = Allocation()) {
        self.income = income
        self.allocation = allocation
    }

    public init(defaults: UserDefaults) {
        self.init()
        apply { defaults.object(forKey: $0.storageKey) }
    }

    /// Income and allocation can arrive independently, locally or via iCloud.
    public mutating func apply(_ value: (SagePreferences.SyncedKey) -> Any?) {
        func number(_ key: SagePreferences.SyncedKey) -> Double? {
            guard let number = value(key) as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                  number.doubleValue.isFinite else { return nil }
            return number.doubleValue
        }

        if let amount = number(.totalMonthlyIncome), amount >= 0, let income = Int(exactly: amount) {
            self.income = income
        }
        if let needs = number(.needsPercent), let wants = number(.wantsPercent), let savings = number(.savingsPercent),
           let allocation = Allocation(needs: needs, wants: wants, savings: savings) {
            self.allocation = allocation
        }
    }

    public func amount(for category: ExpenseCategory?) -> Double {
        let total = Double(income)
        switch category {
        case .needs: return total * allocation.needs
        case .wants: return total * allocation.wants
        case .savings: return total * allocation.savings
        case nil: return total
        }
    }
}
