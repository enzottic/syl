import SageKit
import SwiftData
import SwiftUI

/// Shows the ledger once setup is done, onboarding before that, and recovery when the data can't open.
struct AppRoot<Main: View>: View {
    let services: AppServices
    @ViewBuilder let main: Main

    @AppStorage("hasOpenedAppOnce") private var hasOpenedAppOnce = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isFinishing = false
    @State private var heldSplitLinks: [URL] = []
    #if os(macOS)
    @State private var isMainHidden = false
    #endif
    private let liftDuration = 0.48

    private var configuration: AppConfiguration { services.configuration }

    var body: some View {
        Group {
            switch services.container {
            case let .success(container):
                content.modelContainer(container)
            case let .failure(error):
                DataStoreRecoveryView(error: error)
            }
        }
        .environment(configuration)
        .environment(services.ledgerUpdates)
        .environment(\.relativeDateReference, services.ledgerUpdates?.referenceDate ?? .now)
        .environment(\.categoryColors, configuration.categoryColors)
    }

    private var content: some View {
        ZStack {
            // Lay out the dashboard under the rising panel, keeping it inert until the fade ends.
            if hasOpenedAppOnce {
                main
                    .environment(\.heldSplitLinks, isFinishing ? .constant([]) : $heldSplitLinks)
                    .allowsHitTesting(!isFinishing)
                    .accessibilityHidden(isFinishing)
                    #if os(macOS)
                    // Animate only the opacity, or the sidebar slides into place.
                    .animation(.easeOut(duration: 0.32)) { $0.opacity(isMainHidden ? 0 : 1) }
                    .onAppear { isMainHidden = false }
                    #endif
            }
            if !hasOpenedAppOnce || isFinishing {
                OnboardingView(isFinishing: isFinishing, onFinish: finishOnboarding)
                    .onOpenLink { url in
                        if ExpenseSplit.isLink(url) { heldSplitLinks.append(url) }
                    }
                    .animation(.easeInOut(duration: liftDuration), value: isFinishing)
                    #if os(iOS)
                    .opacity(isFinishing ? 0 : 1)
                    #endif
            }
        }
        .textCase(nil)
        .fontDesign(.rounded)
        .preferredColorScheme(configuration.selectedAppearance.colorScheme)
        .task {
            // Local notifications deliver while suspended; this only replenishes the horizon.
            while !Task.isCancelled {
                guard (try? await Task.sleep(for: .seconds(3_600))) != nil else { return }
                services.ledgerUpdates?.refreshReminders()
            }
        }
        .onChange(of: configuration.hasCompletedSetupOnAnotherDevice, initial: true) { _, completed in
            if !hasOpenedAppOnce, completed {
                WhatsNewStore.markCurrentVersionSeen()
                hasOpenedAppOnce = true
            }
        }
    }

    private func finishOnboarding() {
        #if os(macOS)
        // A split view that shares the window with another view is laid out under the toolbar,
        // so wait for onboarding to clear before showing the dashboard.
        guard !reduceMotion else {
            hasOpenedAppOnce = true
            return
        }
        isMainHidden = true
        withAnimation(.easeInOut(duration: liftDuration)) {
            isFinishing = true
        } completion: {
            hasOpenedAppOnce = true
            isFinishing = false
        }
        #else
        if !reduceMotion {
            withAnimation(.easeOut(duration: 0.32).delay(liftDuration)) {
                isFinishing = true
            } completion: {
                isFinishing = false
            }
        }
        hasOpenedAppOnce = true
        #endif
    }
}
