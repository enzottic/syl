import SwiftUI

struct ExpenseEntrySheetLayout<Content: View, Footer: View>: View {
    let step: Int
    let expandsForOverlay: Bool
    let onDismissAttempt: () -> Void
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        SheetPresentation(step: step, expanded: expandsForOverlay, onDismissAttempt: onDismissAttempt) {
            content
                .frame(maxWidth: .infinity)
                .padding([.horizontal, .top], 24)
                .padding(.bottom, 16)
        } footer: {
            footer
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
        }
        .ignoresSafeArea()
        .presentationSizing(ExpenseEntryPresentationSizing())
        .presentationDragIndicator(.hidden)
        .presentationContentInteraction(.scrolls)
    }
}

// Replacing the hosting controller's root would discard the outgoing page before its transition.
private struct HostedPage: View {
    @Observable
    @MainActor
    final class State {
        var step = 0
        var content = AnyView(EmptyView())
    }

    let state = State()

    var body: some View {
        ZStack(alignment: .top) {
            state.content.id(state.step).transition(.opacity)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct SheetPresentation<Page: View, Footer: View>: UIViewControllerRepresentable {
    let step: Int
    let expanded: Bool
    let onDismissAttempt: () -> Void
    @ViewBuilder var page: Page
    @ViewBuilder var footer: Footer

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.dismissal.onAttempt = onDismissAttempt
        controller.expanded = expanded
        controller.reduceMotion = context.environment.accessibilityReduceMotion

        let state = controller.pageHost.rootView.state
        if state.step != step { controller.scrollView.setContentOffset(.zero, animated: false) }
        withTransaction(context.transaction) {
            state.step = step
            state.content = measured(page, context: context) { [weak controller, step] height in
                // Both pages can report heights during the transition.
                guard let controller, controller.pageHost.rootView.state.step == step else { return }
                controller.pageHeight.constant = height
                controller.view.setNeedsLayout()
            }
        }
        controller.footerHost.rootView = measured(footer, context: context) { [weak controller] height in
            controller?.footerHeight.constant = height
            controller?.view.setNeedsLayout()
        }
        controller.view.setNeedsLayout()
    }

    private func measured(_ content: some View, context: Context, onHeight: @escaping (CGFloat) -> Void) -> AnyView {
        AnyView(
            content
                .environment(\.self, context.environment)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeight($0) }
        )
    }

    final class Controller: UIViewController {
        let scrollView = UIScrollView()
        let pageHost = UIHostingController(rootView: HostedPage())
        let footerHost = UIHostingController(rootView: AnyView(EmptyView()))
        lazy var pageHeight = pageHost.view.heightAnchor.constraint(equalToConstant: 0)
        lazy var footerHeight = footerHost.view.heightAnchor.constraint(equalToConstant: 0)
        let dismissal = DismissAttemptForwarder()
        var expanded = false
        var reduceMotion = false

        private var lastViewportSize: CGSize = .zero
        private var lastFocusedFrame: CGRect?
        private weak var installedSheet: UISheetPresentationController?
        private var installedHeight: CGFloat = 0
        private var installedExpanded = false
        private var appeared = false
        private let identifier = UISheetPresentationController.Detent.Identifier("expense-entry-content")

        override func viewDidLoad() {
            super.viewDidLoad()
            scrollView.translatesAutoresizingMaskIntoConstraints = false
            scrollView.contentInsetAdjustmentBehavior = .never
            scrollView.keyboardDismissMode = .interactive
            view.addSubview(scrollView)
            install(pageHost, in: scrollView)
            install(footerHost, in: view)

            let safe = view.safeAreaLayoutGuide
            let content = scrollView.contentLayoutGuide
            // If the sheet is briefly too small, collapse the viewport rather than compress the footer.
            let viewportBottom = scrollView.bottomAnchor.constraint(equalTo: footerHost.view.topAnchor)
            viewportBottom.priority = UILayoutPriority(999)
            NSLayoutConstraint.activate([
                scrollView.topAnchor.constraint(equalTo: safe.topAnchor),
                scrollView.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
                scrollView.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
                scrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 0),
                viewportBottom,

                pageHost.view.topAnchor.constraint(equalTo: content.topAnchor),
                pageHost.view.leadingAnchor.constraint(equalTo: content.leadingAnchor),
                pageHost.view.trailingAnchor.constraint(equalTo: content.trailingAnchor),
                pageHost.view.bottomAnchor.constraint(equalTo: content.bottomAnchor),
                pageHost.view.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
                pageHeight,

                footerHost.view.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
                footerHost.view.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
                footerHost.view.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
                footerHeight
            ])
        }

        private func install<Body: View>(_ host: UIHostingController<Body>, in parent: UIView) {
            // UIKit already accounts for the keyboard and safe areas.
            host.safeAreaRegions = []
            addChild(host)
            host.view.backgroundColor = .clear
            host.view.translatesAutoresizingMaskIntoConstraints = false
            parent.addSubview(host.view)
            host.didMove(toParent: self)
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            updateSheet()
            revealFocusedField()
        }

        private func revealFocusedField() {
            let size = scrollView.bounds.size
            // Content coordinates don't change during manual scrolling, so we won't fight the user's drag.
            let frame = firstResponder(in: pageHost.view).map { $0.convert($0.bounds, to: scrollView) }
            guard size != lastViewportSize || frame != lastFocusedFrame else { return }
            lastViewportSize = size
            lastFocusedFrame = frame
            guard let frame, size.height > 0 else { return }
            scrollView.scrollRectToVisible(frame.insetBy(dx: 0, dy: -12), animated: false)
        }

        private func firstResponder(in view: UIView) -> UIView? {
            if view.isFirstResponder { return view }
            for child in view.subviews {
                if let responder = firstResponder(in: child) { return responder }
            }
            return nil
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            appeared = true
            updateSheet()
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            appeared = false
        }

        private var enclosingSheet: UISheetPresentationController? {
            var ancestor = parent
            while let controller = ancestor {
                if let sheet = controller.sheetPresentationController
                    ?? controller.presentationController as? UISheetPresentationController
                    ?? controller.popoverPresentationController?.adaptiveSheetPresentationController,
                   let root = sheet.presentedViewController.viewIfLoaded, view.isDescendant(of: root) {
                    return sheet
                }
                ancestor = controller.parent
            }
            return nil
        }

        private func updateSheet() {
            guard pageHeight.constant > 0, footerHeight.constant > 0, let sheet = enclosingSheet else { return }
            dismissal.install(on: sheet)
            let target = ceil(pageHeight.constant + footerHeight.constant + view.safeAreaInsets.top)
            let install = installedSheet !== sheet || sheet.detents.first?.identifier != identifier
            guard install || target != installedHeight || expanded != installedExpanded else { return }
            installedSheet = sheet
            installedHeight = target
            installedExpanded = expanded

            let changes = { [self] in
                if install {
                    sheet.detents = [.custom(identifier: identifier) { [weak self] context in
                        let maximum = context.maximumDetentValue
                        guard let self else { return maximum }
                        let fraction = context.containerTraitCollection.horizontalSizeClass == .regular ? 0.8 : 0.6
                        let overlay = installedExpanded ? maximum * fraction : 0
                        return min(maximum, max(installedHeight, overlay))
                    }]
                    sheet.selectedDetentIdentifier = identifier
                } else {
                    sheet.invalidateDetents()
                }
            }
            if appeared && !reduceMotion {
                sheet.animateChanges(changes)
            } else {
                changes()
            }
        }
    }
}
