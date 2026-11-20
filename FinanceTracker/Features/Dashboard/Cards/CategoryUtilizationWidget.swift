//
//  CategoryUtilizationWidget.swift
//  FinanceTracker
//
//  Created by Enzo on 7/12/26.
//
import SwiftUI
import SageKit

struct CategoryUtilizationWidget: View {
    let selectedMonth: Date

    private let categories: [ExpenseCategory] = [.needs, .wants, .savings]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(categories, id: \.self) { category in
                SingleCategoryUtilizationWidget(category: category, selectedMonth: selectedMonth)
                    .accessibilityIdentifier("dashboard-category-\(category.rawValue)")
                if category != categories.last {
                    Divider()
                }
            }
        }
    }
}

#Preview {
    CategoryUtilizationWidget(selectedMonth: .now)
        .dashboardCard(verticalPadding: 4)
        .padding()
        .environmentInjection()
}
