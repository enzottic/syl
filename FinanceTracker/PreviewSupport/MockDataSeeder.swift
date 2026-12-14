#if DEBUG
import Foundation
import SageKit
import SwiftData
import UIKit

nonisolated enum MockDataSeeder {
    static func seed(into context: ModelContext, seedsAppConfiguration: Bool = true) {
        let existingCount = (try? context.fetchCount(FetchDescriptor<Expense>())) ?? 0
        guard existingCount == 0 else { return }

        if seedsAppConfiguration {
            seedAppConfiguration()
        }

        let cal = Calendar.current
        let today = Date()

        func date(monthsAgo: Int, day: Int) -> Date {
            let targetMonth = cal.date(byAdding: .month, value: -monthsAgo, to: today)!
            let daysInMonth = cal.range(of: .day, in: .month, for: targetMonth)!.count
            var comps = cal.dateComponents([.year, .month], from: targetMonth)
            comps.day = min(day, daysInMonth)
            return cal.date(from: comps)!
        }

        let shopping      = ExpenseTag(name: "Shopping",          uiColor: .systemYellow, emoji: "🛍️", symbolName: "bag.fill")
        let dining        = ExpenseTag(name: "Dining",            uiColor: .systemOrange, emoji: "🍽️", symbolName: "fork.knife")
        let entertainment = ExpenseTag(name: "Entertainment",     uiColor: .systemPink,   emoji: "🍿", symbolName: "film.fill")
        let bills         = ExpenseTag(name: "Bills & Utilities", uiColor: .systemBlue,   emoji: "🏠", symbolName: "house.fill")
        let groceries     = ExpenseTag(name: "Groceries",         uiColor: .systemGreen,  emoji: "🥗", symbolName: "basket.fill")
        let subscriptions = ExpenseTag(name: "Subscriptions",     uiColor: .systemTeal,   emoji: "💻", symbolName: "play.rectangle.fill")
        let travel        = ExpenseTag(name: "Travel",            uiColor: .systemPurple, emoji: "✈️", symbolName: "airplane")
        let other         = ExpenseTag(name: "Other",             uiColor: .systemGray,   emoji: "🔖", symbolName: "ellipsis.circle.fill")

        for tag in [shopping, dining, entertainment, bills, groceries, subscriptions, travel, other] {
            context.insert(tag)
        }

        var all: [Expense] = []

        // MARK: - 5 months ago

        all += [
            Expense(name: "Rent",                  amount: 1400.00, category: .needs,   date: date(monthsAgo: 5, day: 1), tag: bills),
            Expense(name: "Car Insurance",          amount: 148.50,  category: .needs,   date: date(monthsAgo: 5, day: 3), tag: bills),
            Expense(name: "Health Insurance",       amount: 180.00,  category: .needs,   date: date(monthsAgo: 5, day: 5), tag: bills),
            Expense(name: "Phone Bill",             amount: 65.00,   category: .needs,   date: date(monthsAgo: 5, day: 7), tag: bills),
            Expense(name: "Internet",               amount: 55.00,   category: .needs,   date: date(monthsAgo: 5, day: 8), tag: bills),
            Expense(name: "Grocery Run",            amount: 87.45,   category: .needs,   date: date(monthsAgo: 5, day: 9), tag: groceries),
            Expense(name: "Gas Station",            amount: 44.20,   category: .needs,   date: date(monthsAgo: 5, day: 11), tag: other),
            Expense(name: "Grocery Run",            amount: 91.30,   category: .needs,   date: date(monthsAgo: 5, day: 18), tag: groceries),
            Expense(name: "Doctor Copay",           amount: 30.00,   category: .needs,   date: date(monthsAgo: 5, day: 22), tag: other),
            Expense(name: "Gas Station",            amount: 39.80,   category: .needs,   date: date(monthsAgo: 5, day: 27), tag: other),
            Expense(name: "Pharmacy",               amount: 22.50,   category: .needs,   date: date(monthsAgo: 5, day: 29), tag: other),

            Expense(name: "Netflix",                amount: 15.99,   category: .wants,   date: date(monthsAgo: 5, day: 2), tag: subscriptions),
            Expense(name: "Spotify",                amount: 9.99,    category: .wants,   date: date(monthsAgo: 5, day: 2), tag: subscriptions),
            Expense(name: "iCloud+",                amount: 2.99,    category: .wants,   date: date(monthsAgo: 5, day: 2), tag: subscriptions),
            Expense(name: "Gym Membership",         amount: 45.00,   category: .wants,   date: date(monthsAgo: 5, day: 2), tag: other),
            Expense(name: "Hulu",                   amount: 17.99,   category: .wants,   date: date(monthsAgo: 5, day: 2), tag: subscriptions),
            Expense(name: "New Year's Dinner",      amount: 88.00,   category: .wants,   date: date(monthsAgo: 5, day: 3), tag: dining),
            Expense(name: "Coffee",                 amount: 6.50,    category: .wants,   date: date(monthsAgo: 5, day: 5), tag: dining),
            Expense(name: "Dinner – Olive Garden",  amount: 52.40,   category: .wants,   date: date(monthsAgo: 5, day: 6), tag: dining),
            Expense(name: "Winter Jacket",          amount: 89.99,   category: .wants,   date: date(monthsAgo: 5, day: 8), tag: shopping),
            Expense(name: "Coffee",                 amount: 7.25,    category: .wants,   date: date(monthsAgo: 5, day: 12), tag: dining),
            Expense(name: "Happy Hour",             amount: 45.00,   category: .wants,   date: date(monthsAgo: 5, day: 13), tag: dining),
            Expense(name: "Cinema Tickets",         amount: 28.00,   category: .wants,   date: date(monthsAgo: 5, day: 14), tag: entertainment),
            Expense(name: "Sweaters & Scarf",       amount: 74.50,   category: .wants,   date: date(monthsAgo: 5, day: 16), tag: shopping),
            Expense(name: "Movie Snacks",           amount: 14.00,   category: .wants,   date: date(monthsAgo: 5, day: 16), tag: entertainment),
            Expense(name: "Amazon – Accessories",   amount: 47.30,   category: .wants,   date: date(monthsAgo: 5, day: 17), tag: shopping),
            Expense(name: "Sushi Dinner",           amount: 68.00,   category: .wants,   date: date(monthsAgo: 5, day: 19), tag: dining),
            Expense(name: "Lunch with Friends",     amount: 34.00,   category: .wants,   date: date(monthsAgo: 5, day: 20), tag: dining),
            Expense(name: "Amazon – Smart Gadget",  amount: 38.99,   category: .wants,   date: date(monthsAgo: 5, day: 21), tag: shopping),
            Expense(name: "Haircut",                amount: 35.00,   category: .wants,   date: date(monthsAgo: 5, day: 24), tag: other),
            Expense(name: "Video Game",             amount: 69.99,   category: .wants,   date: date(monthsAgo: 5, day: 25), tag: entertainment),
            Expense(name: "Bar with Friends",       amount: 52.00,   category: .wants,   date: date(monthsAgo: 5, day: 26), tag: dining),
            Expense(name: "Coffee",                 amount: 8.75,    category: .wants,   date: date(monthsAgo: 5, day: 27), tag: dining),

            Expense(name: "Emergency Fund",         amount: 300.00,  category: .savings, date: date(monthsAgo: 5, day: 1), tag: other),
            Expense(name: "Investment Transfer",    amount: 500.00,  category: .savings, date: date(monthsAgo: 5, day: 15), tag: other),
        ]

        // MARK: - 4 months ago

        all += [
            Expense(name: "Rent",                   amount: 1400.00, category: .needs,   date: date(monthsAgo: 4, day: 1), tag: bills),
            Expense(name: "Car Insurance",          amount: 148.50,  category: .needs,   date: date(monthsAgo: 4, day: 3), tag: bills),
            Expense(name: "Health Insurance",       amount: 180.00,  category: .needs,   date: date(monthsAgo: 4, day: 5), tag: bills),
            Expense(name: "Phone Bill",             amount: 65.00,   category: .needs,   date: date(monthsAgo: 4, day: 7), tag: bills),
            Expense(name: "Internet",               amount: 55.00,   category: .needs,   date: date(monthsAgo: 4, day: 8), tag: bills),
            Expense(name: "Grocery Run",            amount: 79.90,   category: .needs,   date: date(monthsAgo: 4, day: 7), tag: groceries),
            Expense(name: "Gas Station",            amount: 41.00,   category: .needs,   date: date(monthsAgo: 4, day: 10), tag: other),
            Expense(name: "Grocery Run",            amount: 95.60,   category: .needs,   date: date(monthsAgo: 4, day: 16), tag: groceries),
            Expense(name: "Gas Station",            amount: 37.50,   category: .needs,   date: date(monthsAgo: 4, day: 24), tag: other),
            Expense(name: "Grocery Run",            amount: 68.30,   category: .needs,   date: date(monthsAgo: 4, day: 28), tag: groceries),

            Expense(name: "Netflix",                amount: 15.99,   category: .wants,   date: date(monthsAgo: 4, day: 2), tag: subscriptions),
            Expense(name: "Spotify",                amount: 9.99,    category: .wants,   date: date(monthsAgo: 4, day: 2), tag: subscriptions),
            Expense(name: "iCloud+",                amount: 2.99,    category: .wants,   date: date(monthsAgo: 4, day: 2), tag: subscriptions),
            Expense(name: "Gym Membership",         amount: 45.00,   category: .wants,   date: date(monthsAgo: 4, day: 2), tag: other),
            Expense(name: "Hulu",                   amount: 17.99,   category: .wants,   date: date(monthsAgo: 4, day: 2), tag: subscriptions),
            Expense(name: "Coffee",                 amount: 7.25,    category: .wants,   date: date(monthsAgo: 4, day: 5), tag: dining),
            Expense(name: "Concert Tickets",        amount: 75.00,   category: .wants,   date: date(monthsAgo: 4, day: 8), tag: entertainment),
            Expense(name: "Clothes – Gap",          amount: 62.40,   category: .wants,   date: date(monthsAgo: 4, day: 10), tag: shopping),
            Expense(name: "Coffee",                 amount: 8.50,    category: .wants,   date: date(monthsAgo: 4, day: 12), tag: dining),
            Expense(name: "Flowers",                amount: 45.00,   category: .wants,   date: date(monthsAgo: 4, day: 13), tag: shopping),
            Expense(name: "Valentine's Dinner",     amount: 98.50,   category: .wants,   date: date(monthsAgo: 4, day: 14), tag: dining),
            Expense(name: "Candles & Decor",        amount: 45.00,   category: .wants,   date: date(monthsAgo: 4, day: 16), tag: shopping),
            Expense(name: "Lunch",                  amount: 16.50,   category: .wants,   date: date(monthsAgo: 4, day: 18), tag: dining),
            Expense(name: "Shoes – New Balance",    amount: 89.99,   category: .wants,   date: date(monthsAgo: 4, day: 20), tag: shopping),
            Expense(name: "Sports Bar",             amount: 58.00,   category: .wants,   date: date(monthsAgo: 4, day: 21), tag: dining),
            Expense(name: "Sushi Night",            amount: 44.80,   category: .wants,   date: date(monthsAgo: 4, day: 21), tag: dining),
            Expense(name: "Haircut",                amount: 35.00,   category: .wants,   date: date(monthsAgo: 4, day: 22), tag: other),
            Expense(name: "Amazon – Small Order",   amount: 29.99,   category: .wants,   date: date(monthsAgo: 4, day: 25), tag: shopping),
            Expense(name: "Board Game",             amount: 34.99,   category: .wants,   date: date(monthsAgo: 4, day: 26), tag: entertainment),
            Expense(name: "Movie Night",            amount: 24.00,   category: .wants,   date: date(monthsAgo: 4, day: 28), tag: entertainment),
            Expense(name: "Spa Day",                amount: 65.00,   category: .wants,   date: date(monthsAgo: 4, day: 22), tag: other),

            Expense(name: "Emergency Fund",         amount: 300.00,  category: .savings, date: date(monthsAgo: 4, day: 1), tag: other),
            Expense(name: "Investment Transfer",    amount: 500.00,  category: .savings, date: date(monthsAgo: 4, day: 15), tag: other),
        ]

        // MARK: - 3 months ago

        all += [
            Expense(name: "Rent",                   amount: 1400.00, category: .needs,   date: date(monthsAgo: 3, day: 1), tag: bills),
            Expense(name: "Car Insurance",          amount: 148.50,  category: .needs,   date: date(monthsAgo: 3, day: 3), tag: bills),
            Expense(name: "Health Insurance",       amount: 180.00,  category: .needs,   date: date(monthsAgo: 3, day: 5), tag: bills),
            Expense(name: "Phone Bill",             amount: 65.00,   category: .needs,   date: date(monthsAgo: 3, day: 7), tag: bills),
            Expense(name: "Internet",               amount: 55.00,   category: .needs,   date: date(monthsAgo: 3, day: 8), tag: bills),
            Expense(name: "Grocery Run",            amount: 92.15,   category: .needs,   date: date(monthsAgo: 3, day: 6), tag: groceries),
            Expense(name: "Gas Station",            amount: 46.30,   category: .needs,   date: date(monthsAgo: 3, day: 9), tag: other),
            Expense(name: "Grocery Run",            amount: 84.70,   category: .needs,   date: date(monthsAgo: 3, day: 15), tag: groceries),
            Expense(name: "Dentist",                amount: 95.00,   category: .needs,   date: date(monthsAgo: 3, day: 18), tag: other),
            Expense(name: "Gas Station",            amount: 43.20,   category: .needs,   date: date(monthsAgo: 3, day: 23), tag: other),
            Expense(name: "Grocery Run",            amount: 77.80,   category: .needs,   date: date(monthsAgo: 3, day: 28), tag: groceries),

            Expense(name: "Netflix",                amount: 15.99,   category: .wants,   date: date(monthsAgo: 3, day: 2), tag: subscriptions),
            Expense(name: "Spotify",                amount: 9.99,    category: .wants,   date: date(monthsAgo: 3, day: 2), tag: subscriptions),
            Expense(name: "iCloud+",                amount: 2.99,    category: .wants,   date: date(monthsAgo: 3, day: 2), tag: subscriptions),
            Expense(name: "Gym Membership",         amount: 45.00,   category: .wants,   date: date(monthsAgo: 3, day: 2), tag: other),
            Expense(name: "Hulu",                   amount: 17.99,   category: .wants,   date: date(monthsAgo: 3, day: 2), tag: subscriptions),
            Expense(name: "Adobe Creative Cloud",   amount: 54.99,   category: .wants,   date: date(monthsAgo: 3, day: 5), tag: subscriptions),
            Expense(name: "Brunch",                 amount: 38.50,   category: .wants,   date: date(monthsAgo: 3, day: 8), tag: dining),
            Expense(name: "Coffee",                 amount: 5.75,    category: .wants,   date: date(monthsAgo: 3, day: 10), tag: dining),
            Expense(name: "Plant & Decor",          amount: 65.00,   category: .wants,   date: date(monthsAgo: 3, day: 12), tag: shopping),
            Expense(name: "Spring Clothing",        amount: 134.00,  category: .wants,   date: date(monthsAgo: 3, day: 12), tag: shopping),
            Expense(name: "Lunch",                  amount: 21.50,   category: .wants,   date: date(monthsAgo: 3, day: 14), tag: dining),
            Expense(name: "Ramen Dinner",           amount: 34.00,   category: .wants,   date: date(monthsAgo: 3, day: 17), tag: dining),
            Expense(name: "Taco Tuesday",           amount: 27.60,   category: .wants,   date: date(monthsAgo: 3, day: 18), tag: dining),
            Expense(name: "Theater Tickets",        amount: 85.00,   category: .wants,   date: date(monthsAgo: 3, day: 19), tag: entertainment),
            Expense(name: "Museum Visit",           amount: 22.00,   category: .wants,   date: date(monthsAgo: 3, day: 21), tag: entertainment),
            Expense(name: "Mini Golf",              amount: 24.00,   category: .wants,   date: date(monthsAgo: 3, day: 22), tag: entertainment),
            Expense(name: "Happy Hour",             amount: 55.00,   category: .wants,   date: date(monthsAgo: 3, day: 23), tag: dining),
            Expense(name: "Coffee",                 amount: 8.50,    category: .wants,   date: date(monthsAgo: 3, day: 24), tag: dining),
            Expense(name: "New Sneakers",           amount: 79.99,   category: .wants,   date: date(monthsAgo: 3, day: 27), tag: shopping),
            Expense(name: "Bookstore",              amount: 38.99,   category: .wants,   date: date(monthsAgo: 3, day: 27), tag: entertainment),
            Expense(name: "Italian Dinner",         amount: 72.00,   category: .wants,   date: date(monthsAgo: 3, day: 28), tag: dining),
            Expense(name: "Haircut",                amount: 35.00,   category: .wants,   date: date(monthsAgo: 3, day: 29), tag: other),
            Expense(name: "Amazon – Misc",          amount: 56.00,   category: .wants,   date: date(monthsAgo: 3, day: 30), tag: shopping),

            Expense(name: "Emergency Fund",         amount: 300.00,  category: .savings, date: date(monthsAgo: 3, day: 1), tag: other),
            Expense(name: "Investment Transfer",    amount: 500.00,  category: .savings, date: date(monthsAgo: 3, day: 15), tag: other),
            Expense(name: "Vacation Fund",          amount: 200.00,  category: .savings, date: date(monthsAgo: 3, day: 20), tag: travel),
        ]

        // MARK: - 2 months ago (travel month)

        all += [
            Expense(name: "Rent",                   amount: 1400.00, category: .needs,   date: date(monthsAgo: 2, day: 1), tag: bills),
            Expense(name: "Car Insurance",          amount: 148.50,  category: .needs,   date: date(monthsAgo: 2, day: 3), tag: bills),
            Expense(name: "Health Insurance",       amount: 180.00,  category: .needs,   date: date(monthsAgo: 2, day: 5), tag: bills),
            Expense(name: "Phone Bill",             amount: 65.00,   category: .needs,   date: date(monthsAgo: 2, day: 7), tag: bills),
            Expense(name: "Internet",               amount: 55.00,   category: .needs,   date: date(monthsAgo: 2, day: 8), tag: bills),
            Expense(name: "Grocery Run",            amount: 88.00,   category: .needs,   date: date(monthsAgo: 2, day: 5), tag: groceries),
            Expense(name: "Gas Station",            amount: 50.00,   category: .needs,   date: date(monthsAgo: 2, day: 8), tag: other),
            Expense(name: "Grocery Run",            amount: 72.50,   category: .needs,   date: date(monthsAgo: 2, day: 22), tag: groceries),
            Expense(name: "Gas Station",            amount: 45.00,   category: .needs,   date: date(monthsAgo: 2, day: 27), tag: other),

            Expense(name: "Netflix",                amount: 15.99,   category: .wants,   date: date(monthsAgo: 2, day: 2), tag: subscriptions),
            Expense(name: "Spotify",                amount: 9.99,    category: .wants,   date: date(monthsAgo: 2, day: 2), tag: subscriptions),
            Expense(name: "iCloud+",                amount: 2.99,    category: .wants,   date: date(monthsAgo: 2, day: 2), tag: subscriptions),
            Expense(name: "Gym Membership",         amount: 45.00,   category: .wants,   date: date(monthsAgo: 2, day: 2), tag: other),
            Expense(name: "Hulu",                   amount: 17.99,   category: .wants,   date: date(monthsAgo: 2, day: 2), tag: subscriptions),
            Expense(name: "Adobe Creative Cloud",   amount: 54.99,   category: .wants,   date: date(monthsAgo: 2, day: 5), tag: subscriptions),
            Expense(name: "Coffee",                 amount: 6.50,    category: .wants,   date: date(monthsAgo: 2, day: 7), tag: dining),
            Expense(name: "Flight to Miami",        amount: 280.00,  category: .wants,   date: date(monthsAgo: 2, day: 10), tag: travel),
            Expense(name: "Hotel – 4 nights",       amount: 420.00,  category: .wants,   date: date(monthsAgo: 2, day: 11), tag: travel),
            Expense(name: "Sunscreen & Beach Gear", amount: 42.00,   category: .wants,   date: date(monthsAgo: 2, day: 11), tag: shopping),
            Expense(name: "Beach Dinner",           amount: 76.00,   category: .wants,   date: date(monthsAgo: 2, day: 12), tag: dining),
            Expense(name: "Snorkeling Tour",        amount: 65.00,   category: .wants,   date: date(monthsAgo: 2, day: 13), tag: travel),
            Expense(name: "Car Rental",             amount: 85.00,   category: .wants,   date: date(monthsAgo: 2, day: 13), tag: travel),
            Expense(name: "Seafood Restaurant",     amount: 88.00,   category: .wants,   date: date(monthsAgo: 2, day: 14), tag: dining),
            Expense(name: "Souvenir Shopping",      amount: 55.00,   category: .wants,   date: date(monthsAgo: 2, day: 14), tag: shopping),
            Expense(name: "Airport Lunch",          amount: 18.50,   category: .wants,   date: date(monthsAgo: 2, day: 15), tag: dining),
            Expense(name: "Dinner – Steakhouse",    amount: 85.00,   category: .wants,   date: date(monthsAgo: 2, day: 24), tag: dining),
            Expense(name: "Happy Hour",             amount: 45.00,   category: .wants,   date: date(monthsAgo: 2, day: 28), tag: dining),
            Expense(name: "Amazon – Post-trip",     amount: 39.99,   category: .wants,   date: date(monthsAgo: 2, day: 29), tag: shopping),
            Expense(name: "Coffee",                 amount: 7.25,    category: .wants,   date: date(monthsAgo: 2, day: 29), tag: dining),

            Expense(name: "Emergency Fund",         amount: 300.00,  category: .savings, date: date(monthsAgo: 2, day: 1), tag: other),
            Expense(name: "Investment Transfer",    amount: 300.00,  category: .savings, date: date(monthsAgo: 2, day: 15), tag: other),
        ]

        // MARK: - 1 month ago

        all += [
            Expense(name: "Rent",                   amount: 1400.00, category: .needs,   date: date(monthsAgo: 1, day: 1), tag: bills),
            Expense(name: "Car Insurance",          amount: 148.50,  category: .needs,   date: date(monthsAgo: 1, day: 3), tag: bills),
            Expense(name: "Health Insurance",       amount: 180.00,  category: .needs,   date: date(monthsAgo: 1, day: 5), tag: bills),
            Expense(name: "Phone Bill",             amount: 65.00,   category: .needs,   date: date(monthsAgo: 1, day: 7), tag: bills),
            Expense(name: "Internet",               amount: 55.00,   category: .needs,   date: date(monthsAgo: 1, day: 8), tag: bills),
            Expense(name: "Grocery Run",            amount: 96.40,   category: .needs,   date: date(monthsAgo: 1, day: 4), tag: groceries),
            Expense(name: "Gas Station",            amount: 42.80,   category: .needs,   date: date(monthsAgo: 1, day: 7), tag: other),
            Expense(name: "Grocery Run",            amount: 82.90,   category: .needs,   date: date(monthsAgo: 1, day: 13), tag: groceries),
            Expense(name: "Prescription",           amount: 18.00,   category: .needs,   date: date(monthsAgo: 1, day: 17), tag: other),
            Expense(name: "Grocery Run",            amount: 105.20,  category: .needs,   date: date(monthsAgo: 1, day: 24), tag: groceries),
            Expense(name: "Gas Station",            amount: 40.60,   category: .needs,   date: date(monthsAgo: 1, day: 27), tag: other),

            Expense(name: "Netflix",                amount: 15.99,   category: .wants,   date: date(monthsAgo: 1, day: 2), tag: subscriptions),
            Expense(name: "Spotify",                amount: 9.99,    category: .wants,   date: date(monthsAgo: 1, day: 2), tag: subscriptions),
            Expense(name: "iCloud+",                amount: 2.99,    category: .wants,   date: date(monthsAgo: 1, day: 2), tag: subscriptions),
            Expense(name: "Gym Membership",         amount: 45.00,   category: .wants,   date: date(monthsAgo: 1, day: 2), tag: other),
            Expense(name: "Hulu",                   amount: 17.99,   category: .wants,   date: date(monthsAgo: 1, day: 2), tag: subscriptions),
            Expense(name: "Adobe Creative Cloud",   amount: 54.99,   category: .wants,   date: date(monthsAgo: 1, day: 5), tag: subscriptions),
            Expense(name: "Coffee",                 amount: 6.25,    category: .wants,   date: date(monthsAgo: 1, day: 6), tag: dining),
            Expense(name: "Mother's Day Brunch",    amount: 65.00,   category: .wants,   date: date(monthsAgo: 1, day: 11), tag: dining),
            Expense(name: "Gift for Mom",           amount: 50.00,   category: .wants,   date: date(monthsAgo: 1, day: 11), tag: shopping),
            Expense(name: "Coffee",                 amount: 8.50,    category: .wants,   date: date(monthsAgo: 1, day: 14), tag: dining),
            Expense(name: "Bowling Night",          amount: 32.00,   category: .wants,   date: date(monthsAgo: 1, day: 18), tag: entertainment),
            Expense(name: "Wine Bar",               amount: 55.00,   category: .wants,   date: date(monthsAgo: 1, day: 20), tag: dining),
            Expense(name: "Patio Furniture",        amount: 149.99,  category: .wants,   date: date(monthsAgo: 1, day: 21), tag: shopping),
            Expense(name: "Comedy Show",            amount: 48.00,   category: .wants,   date: date(monthsAgo: 1, day: 22), tag: entertainment),
            Expense(name: "Dinner – Thai Place",    amount: 41.50,   category: .wants,   date: date(monthsAgo: 1, day: 23), tag: dining),
            Expense(name: "Summer Clothes",         amount: 89.99,   category: .wants,   date: date(monthsAgo: 1, day: 24), tag: shopping),
            Expense(name: "Amazon – Electronics",   amount: 78.00,   category: .wants,   date: date(monthsAgo: 1, day: 25), tag: shopping),
            Expense(name: "Kindle Book",            amount: 12.99,   category: .wants,   date: date(monthsAgo: 1, day: 26), tag: entertainment),
            Expense(name: "Haircut",                amount: 35.00,   category: .wants,   date: date(monthsAgo: 1, day: 27), tag: other),
            Expense(name: "Tacos & Drinks",         amount: 29.80,   category: .wants,   date: date(monthsAgo: 1, day: 30), tag: dining),
            Expense(name: "Coffee",                 amount: 7.50,    category: .wants,   date: date(monthsAgo: 1, day: 30), tag: dining),
            Expense(name: "Bar",                    amount: 52.00,   category: .wants,   date: date(monthsAgo: 1, day: 31), tag: dining),

            Expense(name: "Emergency Fund",         amount: 300.00,  category: .savings, date: date(monthsAgo: 1, day: 1), tag: other),
            Expense(name: "Investment Transfer",    amount: 500.00,  category: .savings, date: date(monthsAgo: 1, day: 15), tag: other),
            Expense(name: "Vacation Fund",          amount: 150.00,  category: .savings, date: date(monthsAgo: 1, day: 20), tag: travel),
        ]

        // MARK: - Current month (through today)

        all += [
            Expense(name: "Rent",                   amount: 1400.00, category: .needs,   date: date(monthsAgo: 0, day: 1), tag: bills),
            Expense(name: "Car Insurance",          amount: 148.50,  category: .needs,   date: date(monthsAgo: 0, day: 3), tag: bills),
            Expense(name: "Health Insurance",       amount: 180.00,  category: .needs,   date: date(monthsAgo: 0, day: 5), tag: bills),
            Expense(name: "Phone Bill",             amount: 65.00,   category: .needs,   date: date(monthsAgo: 0, day: 7), tag: bills),
            Expense(name: "Internet",               amount: 55.00,   category: .needs,   date: date(monthsAgo: 0, day: 8), tag: bills),
            Expense(name: "Grocery Run",            amount: 88.75,   category: .needs,   date: date(monthsAgo: 0, day: 6), tag: groceries),
            Expense(name: "Gas Station",            amount: 47.20,   category: .needs,   date: date(monthsAgo: 0, day: 9), tag: other),
            Expense(name: "Grocery Run",            amount: 93.10,   category: .needs,   date: date(monthsAgo: 0, day: 14), tag: groceries),
            Expense(name: "Gas Station",            amount: 44.60,   category: .needs,   date: date(monthsAgo: 0, day: 21), tag: other),
            Expense(name: "Grocery Run",            amount: 79.40,   category: .needs,   date: date(monthsAgo: 0, day: 27), tag: groceries),

            Expense(name: "Netflix",                amount: 15.99,   category: .wants,   date: date(monthsAgo: 0, day: 2), tag: subscriptions),
            Expense(name: "Spotify",                amount: 9.99,    category: .wants,   date: date(monthsAgo: 0, day: 2), tag: subscriptions),
            Expense(name: "iCloud+",                amount: 2.99,    category: .wants,   date: date(monthsAgo: 0, day: 2), tag: subscriptions),
            Expense(name: "Gym Membership",         amount: 45.00,   category: .wants,   date: date(monthsAgo: 0, day: 2), tag: other),
            Expense(name: "Hulu",                   amount: 17.99,   category: .wants,   date: date(monthsAgo: 0, day: 2), tag: subscriptions),
            Expense(name: "Adobe Creative Cloud",   amount: 54.99,   category: .wants,   date: date(monthsAgo: 0, day: 5), tag: subscriptions),
            Expense(name: "Coffee",                 amount: 7.50,    category: .wants,   date: date(monthsAgo: 0, day: 4), tag: dining),
            Expense(name: "Rooftop Bar",            amount: 58.00,   category: .wants,   date: date(monthsAgo: 0, day: 7), tag: dining),
            Expense(name: "Coffee",                 amount: 8.50,    category: .wants,   date: date(monthsAgo: 0, day: 9), tag: dining),
            Expense(name: "Summer Shorts",          amount: 39.99,   category: .wants,   date: date(monthsAgo: 0, day: 10), tag: shopping),
            Expense(name: "Lunch – Deli",           amount: 14.50,   category: .wants,   date: date(monthsAgo: 0, day: 10), tag: dining),
            Expense(name: "Escape Room",            amount: 28.00,   category: .wants,   date: date(monthsAgo: 0, day: 11), tag: entertainment),
            Expense(name: "Amazon Order",           amount: 52.00,   category: .wants,   date: date(monthsAgo: 0, day: 11), tag: shopping),
            Expense(name: "Lunch",                  amount: 17.25,   category: .wants,   date: date(monthsAgo: 0, day: 13), tag: dining),
            Expense(name: "Concert Tickets",        amount: 68.00,   category: .wants,   date: date(monthsAgo: 0, day: 15), tag: entertainment),
            Expense(name: "Coffee",                 amount: 7.75,    category: .wants,   date: date(monthsAgo: 0, day: 16), tag: dining),
            Expense(name: "Board Game Night",       amount: 22.00,   category: .wants,   date: date(monthsAgo: 0, day: 18), tag: entertainment),
            Expense(name: "New Sandals",            amount: 34.99,   category: .wants,   date: date(monthsAgo: 0, day: 20), tag: shopping),
            Expense(name: "Sushi Dinner",           amount: 59.00,   category: .wants,   date: date(monthsAgo: 0, day: 23), tag: dining),
            Expense(name: "Coffee",                 amount: 8.25,    category: .wants,   date: date(monthsAgo: 0, day: 25), tag: dining),
            Expense(name: "Amazon Order",           amount: 41.50,   category: .wants,   date: date(monthsAgo: 0, day: 28), tag: shopping),

            Expense(name: "Emergency Fund",         amount: 300.00,  category: .savings, date: date(monthsAgo: 0, day: 1), tag: other),
        ]

        // Linking to an inserted tag can insert the expense too, so skipping future rows isn't enough.
        for expense in all {
            if cal.compare(expense.date, to: today, toGranularity: .day) == .orderedDescending {
                context.delete(expense)
            } else {
                context.insert(expense)
            }
        }
    }

    private static func seedAppConfiguration() {
        let defaults = SagePreferences.defaults
        let values: [String: Any] = [
            "totalMonthlyIncome": 5000, "needsPercent": 0.5,
            "wantsPercent": 0.3, "savingsPercent": 0.2,
        ]
        for (key, value) in values where defaults.object(forKey: key) == nil {
            defaults.set(value, forKey: key)
        }
        UserDefaults.standard.set(true, forKey: "hasOpenedAppOnce")
    }
}
#endif
