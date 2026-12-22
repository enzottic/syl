#if os(macOS)
import AppKit

/// The schema stores tag colors as `UIColor`, so AppKit's color stands in for it on the Mac.
public typealias UIColor = NSColor

/// Reads and writes the archives UIKit produces for `UIColor`, which iPhones sync through iCloud.
/// An archived `NSColor` would be unreadable there.
nonisolated enum UIColorArchive {
    static func data(for color: NSColor) throws -> Data {
        let archiver = NSKeyedArchiver(requiringSecureCoding: true)
        archiver.setClassName("UIColor", for: ArchivedColor.self)
        archiver.setClassName("UITraitCollection", for: ArchivedTraits.self)
        archiver.encode(ArchivedColor(color), forKey: NSKeyedArchiveRootObjectKey)
        archiver.finishEncoding()
        if let error = archiver.error { throw error }
        return archiver.encodedData
    }

    static func color(from data: Data) throws -> NSColor? {
        let unarchiver = try NSKeyedUnarchiver(forReadingFrom: data)
        unarchiver.setClass(ArchivedColor.self, forClassName: "UIColor")
        unarchiver.setClass(ArchivedTraits.self, forClassName: "UITraitCollection")
        defer { unarchiver.finishDecoding() }
        let archived = unarchiver.decodeObject(of: ArchivedColor.self, forKey: NSKeyedArchiveRootObjectKey)
        if let error = unarchiver.error { throw error }
        return archived?.color
    }

    static let systemColors: [String: NSColor] = [
        "systemRedColor": .systemRed, "systemOrangeColor": .systemOrange, "systemYellowColor": .systemYellow,
        "systemGreenColor": .systemGreen, "systemMintColor": .systemMint, "systemTealColor": .systemTeal,
        "systemCyanColor": .systemCyan, "systemBlueColor": .systemBlue, "systemIndigoColor": .systemIndigo,
        "systemPurpleColor": .systemPurple, "systemPinkColor": .systemPink, "systemBrownColor": .systemBrown,
        "systemGrayColor": .systemGray
    ]
}

private nonisolated struct ColorComponents: Equatable {
    var red, green, blue, alpha: Double

    init(red: Double, green: Double, blue: Double, alpha: Double) {
        (self.red, self.green, self.blue, self.alpha) = (red, green, blue, alpha)
    }

    init(_ color: NSColor, appearance: NSAppearance.Name) {
        var resolved: NSColor?
        NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance {
            resolved = color.usingColorSpace(.extendedSRGB)
        }
        let color = resolved ?? NSColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1)
        self.init(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent, alpha: color.alphaComponent)
    }

    func matches(_ other: ColorComponents) -> Bool {
        zip([red, green, blue, alpha], [other.red, other.green, other.blue, other.alpha]).allSatisfy { abs($0 - $1) < 0.002 }
    }

    var color: NSColor {
        NSColor(colorSpace: .extendedSRGB, components: [red, green, blue, alpha].map { CGFloat($0) }, count: 4)
    }
}

@objc(SylArchivedColor)
private nonisolated final class ArchivedColor: NSObject, NSSecureCoding {
    static let supportsSecureCoding = true

    private let components: ColorComponents
    private let systemName: String?
    private let variants: [ArchivedTraits: ArchivedColor]

    init(components: ColorComponents) {
        self.components = components
        systemName = nil
        variants = [:]
    }

    init(_ color: NSColor) {
        let light = ColorComponents(color, appearance: .aqua)
        let dark = ColorComponents(color, appearance: .darkAqua)
        components = light
        // SwiftUI's palette resolves to its own catalog colors, so compare what they look like.
        systemName = light == dark ? nil : UIColorArchive.systemColors.first {
            ColorComponents($0.value, appearance: .aqua).matches(light)
                && ColorComponents($0.value, appearance: .darkAqua).matches(dark)
        }?.key
        variants = systemName != nil || light == dark ? [:] : [
            ArchivedTraits(style: .light): ArchivedColor(components: light),
            ArchivedTraits(style: .dark): ArchivedColor(components: dark)
        ]
    }

    init?(coder: NSCoder) {
        let alpha = coder.component("UIAlpha") ?? 1
        if let white = coder.component("UIWhite") {
            components = ColorComponents(red: white, green: white, blue: white, alpha: alpha)
        } else if let red = coder.component("UIRed"), let green = coder.component("UIGreen"),
                  let blue = coder.component("UIBlue") {
            components = ColorComponents(red: red, green: green, blue: blue, alpha: alpha)
        } else {
            return nil
        }
        systemName = coder.decodeObject(of: NSString.self, forKey: "UISystemColorName") as String?
        variants = coder.decodeObject(
            of: [NSDictionary.self, ArchivedTraits.self, ArchivedColor.self],
            forKey: "UIDynamicAppDefinedColorsByTraitCollection"
        ) as? [ArchivedTraits: ArchivedColor] ?? [:]
    }

    func encode(with coder: NSCoder) {
        coder.encode(4, forKey: "UIColorComponentCount")
        for (key, value) in [("UIRed", components.red), ("UIGreen", components.green),
                             ("UIBlue", components.blue), ("UIAlpha", components.alpha)] {
            coder.encode(Float(value), forKey: key)
            coder.encode(value, forKey: key + "-Double")
        }
        if let systemName { coder.encode(systemName as NSString, forKey: "UISystemColorName") }
        if !variants.isEmpty {
            coder.encode(variants as NSDictionary, forKey: "UIDynamicAppDefinedColorsByTraitCollection")
        }
    }

    var color: NSColor {
        if let systemName, let color = UIColorArchive.systemColors[systemName] { return color }
        let dark = variant(.dark), light = variant(.light)
        guard dark != light else { return light.color }
        return NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark.color : light.color
        }
    }

    private func variant(_ style: ArchivedTraits.Style) -> ColorComponents {
        variants.filter { $0.key.style == style }.min { $0.key.rank < $1.key.rank }?.value.components ?? components
    }
}

@objc(SylArchivedTraits)
private nonisolated final class ArchivedTraits: NSObject, NSSecureCoding, NSCopying {
    enum Style: Int { case light = 1, dark = 2 }

    static let supportsSecureCoding = true
    private static let prefix = "UITraitCollectionBuiltinTrait-_UITraitName"

    let style: Style
    /// Zero is the standard variant. Higher contrast, gamut and elevation variants rank after it.
    let rank: Int

    init(style: Style) {
        self.style = style
        rank = 0
    }

    init?(coder: NSCoder) {
        style = Style(rawValue: coder.decodeInteger(forKey: Self.prefix + "UserInterfaceStyle")) ?? .light
        rank = ["AccessibilityContrast", "UserInterfaceLevel", "DisplayGamut"].reduce(0) {
            $0 * 2 + (coder.decodeInteger(forKey: Self.prefix + $1) > 0 ? 1 : 0)
        }
    }

    func encode(with coder: NSCoder) {
        // UIKit throws while decoding unless one variant leaves its style unspecified.
        if style == .dark { coder.encode(style.rawValue, forKey: Self.prefix + "UserInterfaceStyle") }
    }

    func copy(with zone: NSZone? = nil) -> Any { self }

    override var hash: Int { style.rawValue << 3 | rank }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? ArchivedTraits else { return false }
        return style == other.style && rank == other.rank
    }
}

private extension NSCoder {
    /// UIKit writes full precision under a second key only when the `Float` loses some.
    nonisolated func component(_ key: String) -> Double? {
        if containsValue(forKey: key + "-Double") { return decodeDouble(forKey: key + "-Double") }
        return containsValue(forKey: key) ? Double(decodeFloat(forKey: key)) : nil
    }
}
#endif
