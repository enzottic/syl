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

    private typealias Keys = SagePreferences.Keys

    public static func load(from defaults: UserDefaults = SagePreferences.defaults) -> CategoryColors {
        CategoryColors(
            needs: defaults.sageColor(forKey: Keys.needsColor) ?? Self.default.needs,
            wants: defaults.sageColor(forKey: Keys.wantsColor) ?? Self.default.wants,
            savings: defaults.sageColor(forKey: Keys.savingsColor) ?? Self.default.savings
        )
    }

    public func save(to defaults: UserDefaults) {
        defaults.setSageColor(needs, forKey: Keys.needsColor)
        defaults.setSageColor(wants, forKey: Keys.wantsColor)
        defaults.setSageColor(savings, forKey: Keys.savingsColor)
    }

    public static func reset(in defaults: UserDefaults) {
        for key in [Keys.needsColor, Keys.wantsColor, Keys.savingsColor] { defaults.removeObject(forKey: key) }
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
