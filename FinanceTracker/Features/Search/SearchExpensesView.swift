import SwiftUI
import SwiftData
import SageKit

struct SearchExpensesView: View {
    @State private var searchText = ""
    @State private var activeSearchText = ""
    @State private var visibleLimit = 100

    var body: some View {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        NavigationStack {
            VStack {
                if query.isEmpty {
                    ContentUnavailableView(
                        "Search All Expenses",
                        systemImage: "magnifyingglass",
                        description: Text("Search by name, note, or tag")
                    )
                } else if activeSearchText.isEmpty {
                    Color.clear
                        .accessibilityHidden(true)
                } else {
                    ExpenseSearchResults(searchText: activeSearchText, visibleLimit: visibleLimit) {
                        visibleLimit += 100
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.sageBackground)
            .navigationTitle("Search")
            .searchable(text: $searchText, prompt: "Search expenses")
            .task(id: query) {
                guard query != activeSearchText else { return }
                if !query.isEmpty { try? await Task.sleep(for: .milliseconds(150)) }
                guard !Task.isCancelled else { return }
                visibleLimit = 100
                activeSearchText = query
            }
            .detailRouteDestinations(in: .search)
            .gradientBackground()
        }
    }
}

private struct ExpenseSearchResults: View {
    @Query private var expenses: [Expense]
    let visibleLimit: Int
    let loadMore: () -> Void

    init(searchText: String, visibleLimit: Int, loadMore: @escaping () -> Void) {
        self.visibleLimit = visibleLimit
        self.loadMore = loadMore
        _expenses = Query(ExpenseFetchDescriptors.search(searchText, visibleLimit: visibleLimit))
    }

    var body: some View {
        if expenses.isEmpty {
            ContentUnavailableView("No matching expenses", systemImage: "magnifyingglass")
        } else {
            List {
                ExpenseList(expenses: Array(expenses.prefix(visibleLimit)), groupedByDay: true)
                if expenses.count > visibleLimit {
                    Button("Load more results", action: loadMore)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .accessibilityIdentifier("search-load-more")
                }
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
    }
}

#Preview {
    SearchExpensesView()
        .environmentInjection()
}
