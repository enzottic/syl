import SwiftUI
import SwiftData
import SageKit

struct SettingsView: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(AppRouter.self) private var router
    @Environment(\.relativeDateReference) private var referenceDate

    @State private var activeDataOperation: DataDeletion?

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $router.settingsPath) {
            SageList {
                if SageModelContainer.isRunningWithoutCloudSync {
                    Section {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("iCloud Sync Is Paused")
                                    .font(.headline)
                                Text("Syl couldn't open your iCloud-synced data, so it's running without sync. Changes stay on this device until sync resumes. Syl tries iCloud again each time it opens.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "icloud.slash")
                        }
                    }
                }
                Section {
                    pageLink(.appearance)
                }

                Section {
                    ForEach([SettingsPage.budget, .recurringExpenses, .notifications, .tags], id: \.self, content: pageLink)
                }

                Section {
                    pageLink(.backup)
                }

                Section {
                    if let feedbackURL = SupportEmail.feedbackURL {
                        Link(destination: feedbackURL) {
                            SettingsListItem(text: "Feedback", icon: "envelope.fill", color: .yellow)
                        }
                        .tint(.primary)
                    } else {
                        SettingsListItem(text: "Feedback unavailable", icon: "envelope.fill", color: .gray)
                    }
                    pageLink(.privacy)
                }

                DataDeletionSection(activeDataOperation: $activeDataOperation)

                #if DEBUG
                Section("Debug") {
                    Button(role: .destructive) {
                        config.resetRemoteSetup()
                        UserDefaults.standard.removeObject(forKey: "hasOpenedAppOnce")
                    } label: {
                        SettingsListItem(text: "Reset Onboarding", icon: "arrow.counterclockwise", color: .orange)
                            .foregroundStyle(.orange)
                    }
                }
                #endif
            }
            .navigationTitle("Settings")
            .gradientBackground()
            .navigationDestination(for: SettingsPage.self) { page in
                switch page {
                case .appearance:
                    AppearanceSettingsSection()
                case .budget:
                    BudgetSettingsSection()
                case .recurringExpenses:
                    RecurringExpensesSettingsSection()
                case .notifications:
                    NotificationsSettingsSection()
                case .tags:
                    TagsSettingsSection(month: referenceDate)
                case .backup:
                    ExpenseBackupSettingsSection()
                case .privacy:
                    PrivacyWebView()
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let activeDataOperation {
                    ProgressView(activeDataOperation.progressMessage)
                        .font(.subheadline)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(.bar)
                        .accessibilityLabel("\(activeDataOperation.progressMessage). In progress.")
                }
            }
        }
    }

    private func pageLink(_ page: SettingsPage) -> some View {
        NavigationLink(value: page) {
            SettingsListItem(text: page.rawValue, icon: page.icon, color: page.color)
        }
    }
}

#Preview {
    @Previewable @State var appConfig: AppConfiguration = .preview
    SettingsView()
        .environment(appConfig)
        .environment(AppRouter())
        .modelContainer(SageModelContainer.preview)
}
