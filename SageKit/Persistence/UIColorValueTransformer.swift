import SwiftUI

@objc(UIColorValueTransformer)
public final class UIColorValueTransformer: ValueTransformer {
    
    public override func transformedValue(_ value: Any?) -> Any? {
        guard let color = value as? UIColor else { return nil }
        
        do {
            #if os(macOS)
            return try UIColorArchive.data(for: color)
            #else
            return try NSKeyedArchiver.archivedData(withRootObject: color, requiringSecureCoding: true)
            #endif
        } catch {
            assertionFailure("Failed to transform `UIColor` to `Data`")
            return nil
        }
    }
    
    public override func reverseTransformedValue(_ value: Any?) -> Any? {
        guard let data = value as? NSData else { return nil }
        
        do {
            #if os(macOS)
            return try UIColorArchive.color(from: data as Data)
            #else
            return try NSKeyedUnarchiver.unarchivedObject(ofClass: UIColor.self, from: data as Data)
            #endif
        } catch {
            assertionFailure("Failed to transform `Data` to `UIColor`")
            return nil
        }
    }
    
    public override class func transformedValueClass() -> AnyClass {
        return UIColor.self
    }
    
    public override class func allowsReverseTransformation() -> Bool {
        return true
    }
}

public extension UIColorValueTransformer {
    static let name = NSValueTransformerName(rawValue: String(describing: UIColorValueTransformer.self))
    
    static nonisolated func register() {
        let transformer = UIColorValueTransformer()
        ValueTransformer.setValueTransformer(transformer, forName: name)
    }
}
