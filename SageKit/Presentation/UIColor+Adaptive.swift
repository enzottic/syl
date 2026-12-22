import SwiftUI

public extension UIColor {
    static func adaptive(light: UIColor, dark: UIColor, increasedContrast: UIColor? = nil) -> UIColor {
        #if os(macOS)
        NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [
                .aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua
            ])
            let isHighContrast = match == .accessibilityHighContrastAqua || match == .accessibilityHighContrastDarkAqua
            if isHighContrast, let increasedContrast { return increasedContrast }
            return match == .darkAqua || match == .accessibilityHighContrastDarkAqua ? dark : light
        }
        #else
        UIColor { traits in
            if traits.accessibilityContrast == .high, let increasedContrast { return increasedContrast }
            return traits.userInterfaceStyle == .dark ? dark : light
        }
        #endif
    }

    func resolved(for scheme: ColorScheme) -> UIColor {
        #if os(macOS)
        var resolved: NSColor?
        NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            resolved = usingColorSpace(.extendedSRGB)
        }
        return resolved ?? self
        #else
        resolvedColor(with: UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light))
        #endif
    }
}

public enum SystemSymbol {
    public static func isAvailable(_ name: String) -> Bool {
        #if os(macOS)
        NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
        #else
        UIImage(systemName: name) != nil
        #endif
    }
}

#if os(macOS)
public extension UIColor {
    static var label: UIColor { .labelColor }
    static var secondarySystemBackground: UIColor { .controlBackgroundColor }
}

public extension Color {
    init(uiColor: UIColor) { self.init(nsColor: uiColor) }
}
#endif
