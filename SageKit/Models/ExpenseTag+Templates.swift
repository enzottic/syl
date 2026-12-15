import Foundation

public extension ExpenseTag {
    /// Each access creates new IDs. Only insert the tags selected during onboarding.
    static var suggestedTags: [ExpenseTag] {
        [.shopping, .dining, .entertainment, .billsAndUtils, .groceries, .subscriptions, .travel, .other]
    }
}
