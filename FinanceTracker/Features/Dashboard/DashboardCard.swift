import SwiftUI

/// Chosen once by `DashboardView` from the size class and available width,
/// so every card adapts the same way without measuring itself.
enum DashboardLayoutStyle {
    /// iPhone, and iPad in Slide Over or narrow Split View: one column, headers above cards.
    case singleColumn
    /// Wide iPad windows: two columns, headers inside cards.
    case twoColumn
}

extension EnvironmentValues {
    @Entry var dashboardLayoutStyle: DashboardLayoutStyle = .singleColumn
}

enum DashboardCardStyle {
    static let cornerRadius: CGFloat = 24
    static let padding: CGFloat = 16
}

extension View {
    func dashboardCard(verticalPadding: CGFloat = DashboardCardStyle.padding) -> some View {
        padding(.horizontal, DashboardCardStyle.padding)
            .padding(.vertical, verticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color(.secondarySystemGroupedBackground),
                in: .rect(cornerRadius: DashboardCardStyle.cornerRadius)
            )
    }
}

/// A titled dashboard card. Row-based content (lists separated by dividers)
/// passes `isRowList` so its rows supply their own vertical padding.
struct DashboardSection<Content: View, Accessory: View>: View {
    @Environment(\.dashboardLayoutStyle) private var style

    let title: LocalizedStringKey
    var isRowList = false
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content

    var body: some View {
        switch style {
        case .singleColumn:
            VStack(alignment: .leading, spacing: 8) {
                header
                    .padding(.horizontal, 4)
                content
                    .dashboardCard(verticalPadding: isRowList ? 4 : DashboardCardStyle.padding)
            }
        case .twoColumn:
            VStack(alignment: .leading, spacing: isRowList ? 4 : 12) {
                header
                content
            }
            .dashboardCard(verticalPadding: isRowList ? 12 : DashboardCardStyle.padding)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            accessory
                .font(.subheadline)
        }
    }
}

extension DashboardSection where Accessory == EmptyView {
    init(title: LocalizedStringKey, isRowList: Bool = false, @ViewBuilder content: () -> Content) {
        self.init(title: title, isRowList: isRowList, accessory: { EmptyView() }, content: content)
    }
}

/// Square tile holding a tag's glyph, shared by the upcoming and recent rows.
struct DashboardIconTile<Glyph: View>: View {
    let color: Color
    var size: CGFloat = 36
    @ViewBuilder var glyph: Glyph

    var body: some View {
        glyph
            .font(.subheadline)
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.15), in: .rect(cornerRadius: size * 0.28))
            .accessibilityHidden(true)
    }
}

struct DashboardProgressBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let progress: Double
    let tint: Color

    private let height: CGFloat = 6

    var body: some View {
        // Sizing the fill rather than scaling it keeps its rounded ends round.
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.secondary.opacity(0.18))
                Capsule()
                    .fill(tint)
                    .frame(width: max(height, proxy.size.width * min(max(progress, 0), 1)))
                    .opacity(progress > 0 ? 1 : 0)
                    .animation(reduceMotion ? nil : .dashboardProgress, value: progress)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}
