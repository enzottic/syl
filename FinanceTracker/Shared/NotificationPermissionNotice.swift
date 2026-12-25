import SwiftUI

struct NotificationPermissionNotice: View {
    @Environment(\.openURL) private var openURL
    /// Set when the system can still ask, so there's no need to visit Settings.
    var requestPermission: (() -> Void)?

    private static var settingsURL: URL? {
        #if os(macOS)
        URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
        #else
        URL(string: UIApplication.openNotificationSettingsURLString)
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                    .accessibilityHidden(true)
                if requestPermission == nil {
                    Text("Notifications are off for Syl. Reminders can’t be delivered until you allow notifications in Settings.")
                } else {
                    Text("Syl doesn’t have permission to send notifications yet. Reminders can’t be delivered until you allow them.")
                }
            }
            Button(requestPermission == nil ? "Open Settings" : "Allow Notifications") {
                if let requestPermission {
                    requestPermission()
                } else if let url = Self.settingsURL {
                    openURL(url)
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

#Preview {
    NotificationPermissionNotice()
    NotificationPermissionNotice {}
}
