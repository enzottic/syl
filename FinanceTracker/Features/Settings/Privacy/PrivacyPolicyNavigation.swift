import Foundation

/// Keep the policy open when the reader follows a link to another page.
enum PrivacyPolicyNavigation {
    enum Decision: Equatable {
        case load
        case openExternally
    }

    enum Frame {
        case main
        case subframe
        /// WKWebView has no destination for `target="_blank"` or `window.open`.
        case newWindow
    }

    static func decision(for url: URL, in frame: Frame, isLinkTap: Bool, policyURL: URL) -> Decision {
        switch frame {
        case .subframe:
            return .load
        case .newWindow:
            return .openExternally
        case .main:
            guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
                // mailto:, tel:, … — WKWebView can't load these and silently drops them.
                return .openExternally
            }
            // Initial load, reload and redirects stay in the web view.
            guard isLinkTap else { return .load }
            return isPolicyPage(url, policyURL: policyURL) ? .load : .openExternally
        }
    }

    private static func isPolicyPage(_ url: URL, policyURL: URL) -> Bool {
        url.host()?.lowercased() == policyURL.host()?.lowercased()
            && trimmedPath(of: url) == trimmedPath(of: policyURL)
    }

    private static func trimmedPath(of url: URL) -> String {
        var path = url.path()
        while path.hasSuffix("/") { path.removeLast() }
        return path
    }
}
