import SwiftUI

public struct CategoryColors: Equatable {
    public var needs: Color
    public var wants: Color
    public var savings: Color
    
    public init(needs: Color, wants: Color, savings: Color) {
        self.needs = needs
        self.wants = wants
        self.savings = savings
    }

    public static let `default` = CategoryColors(
        needs: Color("NeedColor"),
        wants: Color("WantColor"),
        savings: Color("SavingColor")
    )

    private static let needsKey = "categoryColorNeeds"
    private static let wantsKey = "categoryColorWants"
    private static let savingsKey = "categoryColorSavings"

    public static func load(from defaults: UserDefaults = SagePreferences.defaults) -> CategoryColors {
        return CategoryColors(
            needs: defaults.sageColor(forKey: needsKey) ?? Self.default.needs,
            wants: defaults.sageColor(forKey: wantsKey) ?? Self.default.wants,
            savings: defaults.sageColor(forKey: savingsKey) ?? Self.default.savings
        )
    }

    public func save(to defaults: UserDefaults) {
        defaults.setSageColor(needs, forKey: Self.needsKey)
        defaults.setSageColor(wants, forKey: Self.wantsKey)
        defaults.setSageColor(savings, forKey: Self.savingsKey)
    }

    public static func reset(in defaults: UserDefaults) {
        for key in [needsKey, wantsKey, savingsKey] { defaults.removeObject(forKey: key) }
    }

    public func color(for category: ExpenseCategory) -> Color {
        switch category {
        case .needs: return needs
        case .wants: return wants
        case .savings: return savings
        }
    }
}

public extension EnvironmentValues {
    @Entry var categoryColors = CategoryColors.default
}
