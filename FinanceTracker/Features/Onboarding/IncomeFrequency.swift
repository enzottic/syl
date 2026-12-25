import Foundation

enum IncomeFrequency: String, CaseIterable, Identifiable {
    case monthly = "Monthly"
    case biweekly = "Biweekly"
    case weekly = "Weekly"

    var id: Self { self }

    var periodDescription: String {
        switch self {
        case .monthly: "per month, after tax"
        case .biweekly: "every 2 weeks, after tax"
        case .weekly: "per week, after tax"
        }
    }

    var calculationDescription: String {
        self == .monthly ? "Your take-home pay each month." : "Based on \(paychecksPerYear) paychecks per year."
    }

    private var paychecksPerYear: Int {
        switch self {
        case .monthly: 12
        case .biweekly: 26
        case .weekly: 52
        }
    }

    func monthlyIncome(for amount: Int) -> Int {
        // Onboarding and the saved budget use whole currency units.
        return Int((Double(amount) * Double(paychecksPerYear) / 12).rounded())
    }
}
