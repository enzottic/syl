import SwiftUI
import UIKit

/// Runs an action in place of selecting the prominent tab. A selection binding can only reject the
/// tab after UIKit has shown its empty page, which flashes a blank screen.
struct ProminentTabAction: UIViewControllerRepresentable {
    let action: () -> Void

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.interceptor.action = action
        controller.install()
    }

    final class Controller: UIViewController {
        let interceptor = ProminentTabInterceptor()

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            install()
        }

        func install() {
            var ancestor = parent
            while let controller = ancestor {
                if let tabs = tabBarController(in: controller) {
                    interceptor.install(on: tabs)
                    return
                }
                ancestor = controller.parent
            }
        }

        private func tabBarController(in controller: UIViewController) -> UITabBarController? {
            if let tabs = controller as? UITabBarController { return tabs }
            return controller.children.lazy.compactMap { self.tabBarController(in: $0) }.first
        }
    }
}

/// SwiftUI's delegate must still receive callbacks for the tab selection binding to work.
@MainActor
final class ProminentTabInterceptor: NSObject, UITabBarControllerDelegate {
    private weak var original: UITabBarControllerDelegate?
    var action: (() -> Void)?

    func install(on tabs: UITabBarController) {
        guard tabs.delegate !== self else { return }
        original = tabs.delegate
        tabs.delegate = self
    }

    func tabBarController(_ tabBarController: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
        if tab.identifier == tabBarController.prominentTabIdentifier {
            action?()
            return false
        }
        return original?.tabBarController?(tabBarController, shouldSelectTab: tab) ?? true
    }

    override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || (original?.responds(to: selector) ?? false)
    }

    override func forwardingTarget(for selector: Selector!) -> Any? {
        original?.responds(to: selector) == true ? original : nil
    }
}
