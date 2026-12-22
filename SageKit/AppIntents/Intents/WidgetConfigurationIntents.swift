import AppIntents
import WidgetKit

public enum SpendingTrendsPeriod: String, AppEnum {
    case months, weeks

    public static var typeDisplayRepresentation: TypeDisplayRepresentation { "Period" }
    public static var caseDisplayRepresentations: [SpendingTrendsPeriod: DisplayRepresentation] {
        [.months: "Months", .weeks: "Weeks"]
    }
}

public struct SpendingTrendsAppIntent: WidgetConfigurationIntent {
    public static var title: LocalizedStringResource { "Spending Trends" }
    public static var description = IntentDescription("Choose whether to compare months or weeks.")
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Show", default: .months)
    public var period: SpendingTrendsPeriod

    public init() { }
}

public struct CategorySpotlightAppIntent: WidgetConfigurationIntent {
    public static var title: LocalizedStringResource { "Category Spotlight" }
    public static var description = IntentDescription("Choose a budget category to spotlight.")
    public static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Category", default: .needs)
    public var category: ExpenseCategory
    
    public init() { }
}
