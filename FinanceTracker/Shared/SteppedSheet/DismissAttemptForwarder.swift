import SwiftUI
import UIKit

/// SwiftUI's delegate must still receive callbacks for `interactiveDismissDisabled` to work.
@MainActor
final class DismissAttemptForwarder: NSObject, UISheetPresentationControllerDelegate {
    private weak var original: UIAdaptivePresentationControllerDelegate?
    var onAttempt: (() -> Void)?

    func install(from source: UIViewController) -> UISheetPresentationController? {
        var ancestor = source.parent
        while let controller = ancestor {
            if let sheet = controller.sheetPresentationController
                ?? controller.presentationController as? UISheetPresentationController
                ?? controller.popoverPresentationController?.adaptiveSheetPresentationController,
               let root = sheet.presentedViewController.viewIfLoaded, source.view.isDescendant(of: root) {
                if sheet.delegate !== self {
                    original = sheet.delegate
                    sheet.delegate = self
                }
                return sheet
            }
            ancestor = controller.parent
        }
        return nil
    }

    func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
        original?.presentationControllerDidAttemptToDismiss?(presentationController)
        onAttempt?()
    }

    override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || (original?.responds(to: selector) ?? false)
    }

    override func forwardingTarget(for selector: Selector!) -> Any? {
        original?.responds(to: selector) == true ? original : nil
    }
}

struct SheetDismissAttemptHandler: UIViewControllerRepresentable {
    let onAttempt: () -> Void

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.dismissal.onAttempt = onAttempt
        controller.view.setNeedsLayout()
    }

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        let dismissal = DismissAttemptForwarder()
        private weak var sheet: UISheetPresentationController?
        private lazy var backdropTap = UITapGestureRecognizer(target: self, action: #selector(tappedBackdrop))

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            sheet = dismissal.install(from: self)
            guard let container = sheet?.containerView, backdropTap.view !== container else { return }
            backdropTap.delegate = self
            backdropTap.cancelsTouchesInView = false
            container.addGestureRecognizer(backdropTap)
        }

        // iPadOS reports blocked drags to the delegate, but ignores taps on the dimmed backdrop.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let sheet, let presented = sheet.presentedView,
                  sheet.presentedViewController.isModalInPresentation,
                  sheet.presentedViewController.presentedViewController == nil else { return false }
            return !presented.bounds.contains(touch.location(in: presented))
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }

        @objc private func tappedBackdrop() {
            dismissal.onAttempt?()
        }
    }
}
