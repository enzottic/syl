// Watch targets compile this file directly, so keep it Foundation-only.
import Foundation

/// Spending budgets are limits, but exceeding a savings target is a success.
/// Zero or negative amounts mean no budget is set.
@frozen
public enum BudgetStatus: Equatable, Sendable {
    case noBudget
    case noTarget
    case underBudget(remaining: Double)
    case overBudget(by: Double)
    case belowTarget(remaining: Double)
    case targetReached

    @frozen
    public enum Goal: Equatable, Sendable {
        case limit
        case target
    }

    // Floating-point error in a sum must not trigger an over-budget warning.
    static let tolerance = 0.001

    public init(spent: Double, budget: Double, goal: Goal = .limit) {
        guard budget > 0 else {
            self = goal == .target ? .noTarget : .noBudget
            return
        }
        let difference = budget - spent
        switch goal {
        case .limit:
            self = difference < -Self.tolerance ? .overBudget(by: -difference) : .underBudget(remaining: max(difference, 0))
        case .target:
            self = difference > Self.tolerance ? .belowTarget(remaining: difference) : .targetReached
        }
    }

    public var hasBudget: Bool {
        switch self {
        case .noBudget, .noTarget: false
        case .underBudget, .overBudget, .belowTarget, .targetReached: true
        }
    }

    public var isOverBudget: Bool {
        if case .overBudget = self { return true }
        return false
    }

    /// Short status label shared by compact Watch and Widget views, in whole units unless that would read as zero.
    public func compactSummary(currencyCode: String) -> String {
        func text(_ amount: Double) -> String {
            let format = FloatingPointFormatStyle<Double>.Currency(code: currencyCode)
            return amount.formatted(amount > 0 && amount < 1 ? format : format.precision(.fractionLength(0)))
        }
        return switch self {
        case .noBudget: "No budget set"
        case .noTarget: "No savings target"
        case .underBudget(let remaining): "\(text(remaining)) left"
        case .overBudget(let amount): "\(text(amount)) over"
        case .belowTarget(let remaining): "\(text(remaining)) to go"
        case .targetReached: "Target reached"
        }
    }
}
