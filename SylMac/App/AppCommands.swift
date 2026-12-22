import SwiftUI

struct AppCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    let router: AppRouter
    let isSetUp: Bool

    var body: some Commands {
        SidebarCommands()

        CommandGroup(replacing: .newItem) {
            Button("New Expense", systemImage: "plus") {
                openWindow(id: SylMacApp.mainWindow)
                router.addExpense()
            }
            .keyboardShortcut("n")
            .disabled(!isSetUp)
        }

        CommandGroup(before: .sidebar) {
            ForEach(Array(SidebarItem.allCases.enumerated()), id: \.element) { index, item in
                Button(item.title, systemImage: item.symbol) { show(item) }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
            }
            .disabled(!isSetUp)
            Divider()
        }

        CommandGroup(replacing: .textEditing) {
            Button("Find Expenses…", systemImage: "magnifyingglass") { show(.search) }
                .keyboardShortcut("f")
                .disabled(!isSetUp)
        }

        CommandGroup(replacing: .help) {
            Link("Privacy Policy", destination: URL(string: "https://getsyl.app/privacy")!)
            if let feedbackURL = SupportEmail.feedbackURL {
                Link("Send Feedback…", destination: feedbackURL)
            }
        }
    }

    private func show(_ item: SidebarItem) {
        openWindow(id: SylMacApp.mainWindow)
        router.sidebarItem = item
    }
}
