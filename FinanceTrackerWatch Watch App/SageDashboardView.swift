import SwiftUI

struct SageDashboardView: View {
    private enum Page: String {
        case budget, week, upcoming, trends
    }

    @Environment(SnapshotManager.self) private var snapshotManager
    @State private var selection = Page.budget
    @State private var focusedCategory: String?

    var body: some View {
        if let snapshot = snapshotManager.snapshot {
            TimelineView(.everyMinute) { context in
                let now = snapshotManager.previewDate ?? context.date
                NavigationStack {
                    TabView(selection: $selection) {
                        BudgetDialPage(snapshot: snapshot, now: now, focusedCategory: $focusedCategory)
                            .tag(Page.budget)
                        WeekPage(snapshot: snapshot, now: now)
                            .tag(Page.week)
                        UpcomingPage(snapshot: snapshot, now: now)
                            .tag(Page.upcoming)
                        WatchSpendingChart(snapshot: snapshot, now: now)
                            .tag(Page.trends)
                    }
                    .tabViewStyle(.verticalPage)
                }
            }
            .onOpenURL { _ in
                selection = .budget
                focusedCategory = nil
            }
            #if DEBUG
            .onAppear {
                #if targetEnvironment(simulator)
                let arguments = ProcessInfo.processInfo.arguments
                if let index = arguments.firstIndex(of: "-watch-page"), arguments.indices.contains(index + 1) {
                    let name = arguments[index + 1]
                    selection = Page(rawValue: name) ?? .budget
                    focusedCategory = snapshot.categories.first { $0.id == name }?.id
                }
                #endif
            }
            #endif
        } else {
            ContentUnavailableView("Not synced yet", systemImage: "iphone.and.arrow.right.outward",
                                   description: Text("Open Syl on your iPhone to send your spending summary."))
        }
    }
}

extension View {
    /// Shares the clock's row, leaving the rest of the screen to the page.
    func watchPageTitle(_ title: String) -> some View {
        toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Text(title)
                    .font(WatchStyle.title)
                    .foregroundStyle(WatchStyle.label)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }
}

#Preview("Empty") {
    SageDashboardView().environment(SnapshotManager())
}

#Preview("Full") {
    SageDashboardView().environment(SnapshotManager.preview)
}
