import SwiftUI
import AppIntents

public enum ExpenseCategory: String, CaseIterable, Codable, AppEnum {
    case needs = "Needs"
    case wants = "Wants"
    case savings = "Savings"

    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "Expense Category"

    public static var caseDisplayRepresentations: [ExpenseCategory: DisplayRepresentation] = [
        .needs: "Needs",
        .wants: "Wants",
        .savings: "Savings"
    ]

    public func color(in colors: CategoryColors) -> Color {
        colors.color(for: self)
    }

    public var symbolName: String {
        switch self {
        case .needs: "house"
        case .wants: "heart"
        case .savings: "leaf"
        }
    }

    public var budgetGoal: BudgetStatus.Goal {
        self == .savings ? .target : .limit
    }
    
    public var description: String {
        switch self {
        case .needs: "Essentials like bills and groceries."
        case .wants: "Non-essentials like entertainment, dining-out, etc."
        case .savings: "Money set aside to save."
        }
    }
}
