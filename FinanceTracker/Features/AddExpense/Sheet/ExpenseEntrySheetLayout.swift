import SwiftUI

struct ExpenseEntrySheetLayout<Content: View, Footer: View>: View {
    let step: Int
    let expandsForOverlay: Bool
    let onDismissAttempt: () -> Void
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    @State private var pageHeight: CGFloat = 0
    @State private var footerHeight: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                content
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .frame(maxHeight: pageHeight > 0 ? pageHeight : nil)
            .id(step)
            .transition(.blurReplace)

            footer
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footerHeight = $0 }
                .transaction { $0.animation = nil }
        }
        .padding(.top, 8)
        .frame(maxHeight: .infinity, alignment: .top)
        .background {
            SheetPresentation(
                height: pageHeight > 0 && footerHeight > 0 ? pageHeight + footerHeight + 8 : 0,
                expanded: expandsForOverlay,
                onDismissAttempt: onDismissAttempt
            )
            .ignoresSafeArea()
        }
        .presentationSizing(ExpenseEntryPresentationSizing())
        .presentationDragIndicator(.hidden)
        .presentationContentInteraction(.scrolls)
    }
}

/// Only the native sheet needs UIKit: it supplies the live maximum height and
/// reports blocked dismissal attempts. Controls stay in SwiftUI's focus tree.
private struct SheetPresentation: UIViewControllerRepresentable {
    let height: CGFloat
    let expanded: Bool
    let onDismissAttempt: () -> Void

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.dismissal.onAttempt = onDismissAttempt
        controller.height = height
        controller.expanded = expanded
        controller.reduceMotion = context.environment.accessibilityReduceMotion
        controller.view.setNeedsLayout()
    }

    final class Controller: UIViewController {
        let dismissal = DismissAttemptForwarder()
        var height: CGFloat = 0
        var expanded = false
        var reduceMotion = false

        private weak var installedSheet: UISheetPresentationController?
        private var installedHeight: CGFloat = 0
        private var installedExpanded = false
        private var appeared = false
        private let identifier = UISheetPresentationController.Detent.Identifier("expense-entry-content")

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            updateSheet()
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
            guard height > 0, let sheet = enclosingSheet else { return }
            dismissal.install(on: sheet)
            let target = ceil(height + view.safeAreaInsets.top)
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
