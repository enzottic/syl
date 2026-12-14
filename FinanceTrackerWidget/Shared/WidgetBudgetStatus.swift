import Foundation
import SageKit

extension WidgetCurrencyEntry {
    func description(of status: BudgetStatus) -> String {
        switch status {
        case .noBudget: "No budget"
        case .noTarget: "No target"
        case .underBudget(let remaining): "\(currencyString(remaining)) left"
        case .overBudget(let amount): "\(currencyString(amount)) over budget"
        case .belowTarget(let remaining): "\(currencyString(remaining)) to target"
        case .targetReached: "Target reached"
        }
    }
}
