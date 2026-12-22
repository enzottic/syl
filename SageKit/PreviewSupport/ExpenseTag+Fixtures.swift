import Foundation
import SwiftUI

public extension ExpenseTag {
    // Default tag templates shared by onboarding, previews, and debug seeding.
    static var shopping: ExpenseTag      { .init(name: "Shopping",          uiColor: .systemYellow, emoji: "🛍️", symbolName: "bag.fill") }
    static var dining: ExpenseTag        { .init(name: "Dining",            uiColor: .systemOrange, emoji: "🍽️", symbolName: "fork.knife") }
    static var entertainment: ExpenseTag { .init(name: "Entertainment",     uiColor: .systemPink,   emoji: "🍿", symbolName: "film.fill") }
    static var billsAndUtils: ExpenseTag { .init(name: "Bills & Utilities", uiColor: .systemBlue,   emoji: "🏠", symbolName: "house.fill") }
    static var groceries: ExpenseTag     { .init(name: "Groceries",         uiColor: .systemGreen,  emoji: "🥗", symbolName: "basket.fill") }
    static var subscriptions: ExpenseTag { .init(name: "Subscriptions",     uiColor: .systemTeal,   emoji: "💻", symbolName: "play.rectangle.fill") }
    static var travel: ExpenseTag        { .init(name: "Travel",            uiColor: .systemPurple, emoji: "✈️", symbolName: "airplane") }
    static var other: ExpenseTag         { .init(name: "Other",             uiColor: .systemGray,   emoji: "🔖", symbolName: "ellipsis.circle.fill") }
}
