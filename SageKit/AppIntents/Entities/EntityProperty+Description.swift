import AppIntents
import Foundation

// Older systems only have type-specific title initializers. A protocol initializer
// lets us use their factory functions while keeping the SDK and OS checks in one place.
private protocol VersionedEntityProperty {}
extension EntityProperty: VersionedEntityProperty {}

private extension VersionedEntityProperty {
    init<Value>(
        title: LocalizedStringResource,
        description: LocalizedStringResource,
        legacy: (LocalizedStringResource) -> Self
    ) where Self == EntityProperty<Value> {
        #if canImport(AppIntents, _version: 301.2)
        if #available(iOS 27.3, macOS 27.3, *) {
            self = EntityProperty(title: title, description: description, authenticationPolicy: nil)
            return
        }
        #endif
        self = legacy(title)
    }
}

extension EntityProperty {
    convenience init(title: LocalizedStringResource, description: LocalizedStringResource) where Value == String {
        self.init(title: title, description: description, legacy: Self.init(title:))
    }

    convenience init(title: LocalizedStringResource, description: LocalizedStringResource) where Value == Double {
        self.init(title: title, description: description, legacy: Self.init(title:))
    }

    convenience init(title: LocalizedStringResource, description: LocalizedStringResource) where Value == Date {
        self.init(title: title, description: description, legacy: Self.init(title:))
    }

    convenience init(title: LocalizedStringResource, description: LocalizedStringResource) where Value == Bool {
        self.init(title: title, description: description, legacy: Self.init(title:))
    }

    convenience init(title: LocalizedStringResource, description: LocalizedStringResource) where Value == ExpenseCategory {
        self.init(title: title, description: description, legacy: Self.init(title:))
    }

    convenience init(title: LocalizedStringResource, description: LocalizedStringResource) where Value == [ExpenseTagEntity] {
        self.init(title: title, description: description, legacy: Self.init(title:))
    }
}
