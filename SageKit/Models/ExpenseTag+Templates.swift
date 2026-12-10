import Foundation

public extension ExpenseTag {
    /// Templates shown during onboarding. Each call produces fresh instances with new UUIDs —
    /// they are only inserted into the store if the user selects them.
    static var suggestedTags: [ExpenseTag] {
        [.shopping, .dining, .entertainment, .billsAndUtils, .groceries, .subscriptions, .travel, .other]
    }
}
