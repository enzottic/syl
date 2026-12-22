import SwiftUI
import SageKit

struct OnboardingFade<ID: Hashable, Content: View>: View {
    let id: ID
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            content.id(id).transition(transition)
        }
    }

    private var transition: AnyTransition {
        guard !reduceMotion else { return .identity }
        // Finish removing the old layout before showing text in its new position.
        let fadeOut = 0.12
        return .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.2).delay(fadeOut)),
            removal: .opacity.animation(.easeIn(duration: fadeOut))
        )
    }
}

struct OnboardingPage<Detail: View, Content: View, Footer: View>: View {
    let step: OnboardingView.OnboardingStep
    let isFinishing: Bool
    @ViewBuilder var detail: Detail
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var focusedHeading: OnboardingView.OnboardingStep?
    @State private var scrollPosition = ScrollPosition(edge: .top)
    @Namespace private var launchGeometry
    @State private var welcomePhase = WelcomePhase.launch

    private enum WelcomePhase {
        case launch, revealing, ready
    }

    private var phase: WelcomePhase {
        step == .welcome && !reduceMotion ? welcomePhase : .ready
    }
    private var launching: Bool { phase == .launch }
    private var isInteractive: Bool { phase == .ready && !isFinishing }

    // Let the system launch snapshot dissolve before moving the mark underneath it.
    private let markAnimation = Animation.smooth(duration: 0.48).delay(0.22)

    var body: some View {
        VStack(spacing: 0) {
            page
            OnboardingFade(id: step == .welcome) { footer }
                .opacity(launching || isFinishing ? 0 : 1)
                .offset(y: isFinishing ? -24 : 0)
                .animation(.easeOut(duration: 0.2), value: isFinishing)
        }
        .overlay {
            if launching {
                // Match the mark in Launch Screen.storyboard, centered in the window rather than the safe area.
                Color.clear
                    .matchedGeometryEffect(id: "mark", in: launchGeometry)
                    .frame(width: 64, height: 75)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .matchedGeometryEffect(id: "sky", in: launchGeometry, anchor: .top)
                    .ignoresSafeArea()
            }
        }
        .allowsHitTesting(isInteractive)
        .accessibilityHidden(!isInteractive)
        .onChange(of: scenePhase, initial: true) { beginWelcome() }
        .task(id: isInteractive ? step : nil) {
            if isInteractive { focusedHeading = step }
        }
    }

    private func beginWelcome() {
        guard welcomePhase == .launch else { return }
        guard step == .welcome, !reduceMotion else {
            welcomePhase = .ready
            return
        }
        guard scenePhase == .active else { return }
        withAnimation(.easeOut(duration: 0.32).delay(1.02)) {
            welcomePhase = .revealing
        } completion: {
            welcomePhase = .ready
        }
    }

    private var page: some View {
        GeometryReader { viewport in
            let compact = viewport.size.height < 620
            let headerHeight = viewport.size.height * headerFraction(compact: compact)
            // Income and allocation share the mark and number unless the controls stack above the amount.
            let sharesIncomeHeader = step == .allocation && !dynamicTypeSize.isAccessibilitySize
            ScrollView {
                VStack(spacing: 0) {
                    OnboardingFade(id: sharesIncomeHeader ? .budget : step) {
                        VStack(spacing: compact ? 4 : 14) {
                            illustration(compact: compact)
                                .accessibilityHidden(true)
                            if step != .welcome {
                                OnboardingFade(id: step) { heading }
                                detail
                            }
                        }
                    }
                    .opacity(isFinishing ? 0 : 1)
                    .animation(.easeOut(duration: 0.14), value: isFinishing)
                    .frame(maxWidth: 520)
                    .padding(.horizontal, 24)
                    .padding(.vertical, compact ? 6 : 16)
                    .frame(maxWidth: .infinity, minHeight: headerHeight)
                    .padding(.top, viewport.safeAreaInsets.top)
                    .background {
                        DaylightBackground(bottomEdge: .curved(visibleFraction: isFinishing ? 0 : 1))
                            .overlay {
                                Color.sage.opacity(launching ? 1 : 0)
                                    .animation(markAnimation, value: launching)
                            }
                            .matchedGeometryEffect(id: "sky", in: launchGeometry, anchor: .top, isSource: !launching)
                            .animation(.smooth(duration: 0.46).delay(0.7), value: launching)
                    }

                    OnboardingFade(id: step) {
                        if step == .welcome {
                            heading
                                .opacity(launching ? 0 : 1)
                                .padding(.horizontal, 24)
                                .padding(.top, 56)
                                .padding(.bottom, 24)
                        } else {
                            content
                                .frame(maxWidth: 520)
                                .padding(.horizontal, 24)
                                .padding(.top, compact ? 18 : 32)
                                .padding(.bottom, compact ? 4 : 16)
                                .frame(maxHeight: .infinity)
                        }
                    }
                    .opacity(isFinishing ? 0 : 1)
                    .offset(y: isFinishing ? -24 : 0)
                    .animation(.easeOut(duration: 0.2), value: isFinishing)
                }
                // Fill the page exactly, so a tall header takes room from the content instead of making it scroll.
                .frame(minHeight: viewport.size.height + viewport.safeAreaInsets.top, alignment: .top)
            }
            .scrollIndicators(step == .budget ? .never : .automatic)
            .ignoresSafeArea(.container, edges: .top)
            .scrollClipDisabled(phase != .ready)
            .scrollPosition($scrollPosition)
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: step) { scrollPosition.scrollTo(edge: .top) }
        }
    }

    private func headerFraction(compact: Bool) -> CGFloat {
        switch step {
        case .welcome: 0.59
        case .tags: compact ? 0.28 : 0.31
        case .complete: compact ? 0.30 : 0.34
        case .sync, .reminders: 0.46
        case .budget, .allocation: compact ? 0.40 : 0.43
        }
    }

    private var heading: some View {
        let title: LocalizedStringKey = switch step {
        case .welcome: "welcome to syl"
        case .budget: "your income"
        case .allocation: "set your budget"
        case .sync: "sync your expenses"
        case .tags: "choose your tags"
        case .reminders: "enable reminders?"
        case .complete: "your budget is ready!"
        }
        let size: CGFloat = switch step {
        case .welcome: 38
        case .budget, .allocation: 35
        default: 32
        }
        return Text(title)
            .font(.custom("MomoTrustDisplay-Regular", size: size, relativeTo: .largeTitle))
            .fontDesign(nil)
            .foregroundStyle(colorScheme == .dark ? Color.primary : .onSage)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($focusedHeading, equals: step)
            .accessibilityIdentifier(step == .welcome ? "onboarding-welcome-title" : "onboarding-step-title")
    }

    @ViewBuilder
    private func illustration(compact: Bool) -> some View {
        let mark = Image("LaunchIcon")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .foregroundStyle(launching ? Color.white : .sage)

        switch step {
        case .welcome:
            mark
                .matchedGeometryEffect(id: "mark", in: launchGeometry, isSource: !launching)
                .animation(markAnimation, value: launching)
                .frame(height: 184)
        case .budget, .allocation:
            mark.frame(height: compact ? 30 : 39)
        case .complete:
            mark.frame(height: compact ? 48 : 64)
        case .sync:
            ZStack(alignment: .top) {
                HStack(spacing: -8) {
                    Image(systemName: "iphone")
                    Image(systemName: "ipad.landscape")
                }
                .font(.system(size: 98, weight: .thin))
                .foregroundStyle(.sageTint)
                .padding(.top, 28)

                Image(systemName: "icloud.fill")
                    .font(.system(size: 80))
                    .foregroundStyle(.sage)
                    .overlay {
                        Image(systemName: "arrow.trianglehead.2.clockwise")
                            .font(.system(size: 32, weight: .semibold))
                            .foregroundStyle(.white)
                    }
            }
        case .tags:
            Image(systemName: "tag.fill")
                .background { Image(systemName: "tag.fill").offset(x: -10, y: -5).opacity(0.45) }
                .font(.system(size: 60))
                .foregroundStyle(.sage)
        case .reminders:
            Image(systemName: "bell.and.waves.left.and.right.fill")
                .font(.system(size: 96))
                .foregroundStyle(.sage, .sageTint)
                .rotationEffect(.degrees(11))
                .padding(.vertical, 12)
        }
    }
}
