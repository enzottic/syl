import Testing
@testable import SageKit

@Suite("Budget status")
struct BudgetStatusTests {
    @Test(arguments: [(100.4, "0.40"), (112.6, "13"), (99.75, "0.25"), (100, "0"), (40, "60")])
    func compactLabelShowsCentsOnlyBelowOneUnit(spent: Double, amount: String) {
        let status = BudgetStatus(spent: spent, budget: 100)
        #expect(status.compactSummary(currencyCode: "USD") == "$\(amount) \(status.isOverBudget ? "over" : "left")")
    }

    @Test(arguments: [(0.0, 0.0), (0.0, 12.5), (-50.0, 10.0)])
    func nonPositiveBudgetsSetNeitherALimitNorATarget(budget: Double, spent: Double) {
        let spending = BudgetStatus(spent: spent, budget: budget)
        let savings = BudgetStatus(spent: spent, budget: budget, goal: .target)
        #expect(spending == .noBudget)
        #expect(savings == .noTarget)
        #expect(!spending.hasBudget && !savings.hasBudget)
        #expect(!spending.isOverBudget && !savings.isOverBudget)
    }

    @Test(arguments: [(-40.0, 540.0), (0.0, 500.0), (500.0, 0.0)])
    func remainingBudgetIncludesRefundsAndAllowsExactSpending(spent: Double, remaining: Double) {
        let status = BudgetStatus(spent: spent, budget: 500)
        #expect(status == .underBudget(remaining: remaining))
        #expect(status.hasBudget)
        #expect(!status.isOverBudget)
    }

    @Test
    func spendingPastTheBudgetIsOverBudget() {
        let status = BudgetStatus(spent: 625, budget: 500)
        #expect(status == .overBudget(by: 125))
        #expect(status.isOverBudget)
    }

    @Test
    func floatingPointSumsJustPastTheBudgetAreNotOver() {
        let spent = 0.1 + 0.2
        #expect(BudgetStatus(spent: spent, budget: 0.3) == .underBudget(remaining: 0))
        #expect(BudgetStatus(spent: 0.31, budget: 0.3).isOverBudget)
    }

    @Test(arguments: [300.0, 300.0004, 450.0])
    func savingsAtOrPastTargetIsReachedNotOverBudget(saved: Double) {
        let status = BudgetStatus(spent: saved, budget: 300, goal: .target)
        #expect(status == .targetReached)
        #expect(status.hasBudget)
        #expect(!status.isOverBudget)
    }

    @Test(arguments: [(0.0, 300.0), (120.0, 180.0)])
    func savingsShortOfTargetIsBelowTarget(saved: Double, remaining: Double) {
        let status = BudgetStatus(spent: saved, budget: 300, goal: .target)
        #expect(status == .belowTarget(remaining: remaining))
        #expect(!status.isOverBudget)
    }
}
