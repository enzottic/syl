import AppKit
import SwiftUI
import Testing
@testable import SageKit

/// The fixtures are archives an iPhone wrote, so they fail if the Mac stops understanding synced tag colors.
@Suite("UIColor archives")
struct UIColorArchiveTests {
    @Test(arguments: [
        ("rgb", [0.2, 0.4, 0.6, 1]), ("white", [0.3, 0.3, 0.3, 1]), ("displayP3", [1.09221, -0.1952614, -0.09594763, 0.8])
    ])
    func readsStaticColorsFromIPhone(name: String, expected: [Double]) throws {
        let color = try #require(try UIColorArchive.color(from: try fixture(name)))
        #expect(isClose(components(color, .light), expected))
        #expect(isClose(components(color, .dark), expected))
    }

    @Test
    func readsSystemAndAdaptiveColorsFromIPhone() throws {
        #expect(try UIColorArchive.color(from: try fixture("systemGreen")) == .systemGreen)

        let adaptive = try #require(try UIColorArchive.color(from: try fixture("adaptive")))
        #expect(isClose(components(adaptive, .light), [0, 0, 1, 1]))
        #expect(isClose(components(adaptive, .dark), [1, 0, 0, 1]))
    }

    @Test(arguments: [
        NSColor(srgbRed: 0.1, green: 0.2, blue: 0.3, alpha: 0.5), .systemPink, NSColor(Color.mint),
        .adaptive(light: .green, dark: .red)
    ])
    func roundTripsMacColors(color: NSColor) throws {
        let restored = try #require(try UIColorArchive.color(from: try UIColorArchive.data(for: color)))
        for scheme in [ColorScheme.light, .dark] {
            #expect(isClose(components(restored, scheme), components(color, scheme)))
        }
    }

    @Test
    func writesClassesAndNamesUIKitUnderstands() throws {
        let system = try objects(in: UIColorArchive.data(for: NSColor(Color.mint)))
        #expect(system.contains { $0 as? String == "systemMintColor" })
        #expect(classNames(system) == ["UIColor"])

        let adaptive = try objects(in: UIColorArchive.data(for: .adaptive(light: .green, dark: .red)))
        #expect(classNames(adaptive).isSuperset(of: ["UIColor", "UITraitCollection"]))
        #expect(!classNames(adaptive).contains { $0.contains("NSColor") || $0.contains("Archived") })
        // UIKit throws an exception while decoding if every variant names a style.
        let styles = adaptive.compactMap { $0 as? [String: Any] }
            .filter { $0["UIRed"] == nil && $0["$classname"] == nil && $0["NS.keys"] == nil }
            .map { $0["UITraitCollectionBuiltinTrait-_UITraitNameUserInterfaceStyle"] as? Int }
        #expect(Set(styles) == [nil, 2])
    }

    private func components(_ color: NSColor, _ scheme: ColorScheme) -> [Double] {
        let color = color.resolved(for: scheme)
        return [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent].map(Double.init)
    }

    private func isClose(_ lhs: [Double], _ rhs: [Double]) -> Bool {
        zip(lhs, rhs).allSatisfy { abs($0 - $1) < 0.002 }
    }

    private func objects(in data: Data) throws -> [Any] {
        let archive = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        return try #require(archive?["$objects"] as? [Any])
    }

    private func classNames(_ objects: [Any]) -> Set<String> {
        Set(objects.compactMap { ($0 as? [String: Any])?["$classname"] as? String })
    }

    private func fixture(_ name: String) throws -> Data {
        try #require(Self.iPhoneArchives[name].flatMap { Data(base64Encoded: $0) })
    }

    private static let iPhoneArchives = [
        "rgb": "YnBsaXN0MDDUAQIDBAUGBwpYJHZlcnNpb25ZJGFyY2hpdmVyVCR0b3BYJG9iamVjdHMSAAGGoF8QD05TS2V5ZWRBcmNoaXZlctEICVRyb290gAGjCwwjVSRudWxs2w0ODxAREhMUFRYXGBkaGxwdHh8gISJfEBVVSUNvbG9yQ29tcG9uZW50Q291bnRXVUlHcmVlblZVSUJsdWVdVUlCbHVlLURvdWJsZVdVSUFscGhhVU5TUkdCXFVJUmVkLURvdWJsZVVVSVJlZFxOU0NvbG9yU3BhY2VWJGNsYXNzXlVJR3JlZW4tRG91YmxlEAQiPszMzSI/GZmaIz/jMzMzMzMzIj+AAABLMC4yIDAuNCAwLjYjP8mZmZmZmZoiPkzMzRACgAIjP9mZmZmZmZrTJCUmJygqWiRjbGFzc25hbWVYJGNsYXNzZXNbJGNsYXNzaGludHNXVUlDb2xvcqInKVhOU09iamVjdKErV05TQ29sb3IACAARABoAJAApADIANwBJAEwAUQBTAFcAXQB0AIwAlACbAKkAsQC3AMQAygDXAN4A7QDvAPQA+QECAQcBEwEcASEBIwElAS4BNQFAAUkBVQFdAWABaQFrAAAAAAAAAgEAAAAAAAAALAAAAAAAAAAAAAAAAAAAAXM=",
        "white": "YnBsaXN0MDDUAQIDBAUGBwpYJHZlcnNpb25ZJGFyY2hpdmVyVCR0b3BYJG9iamVjdHMSAAGGoF8QD05TS2V5ZWRBcmNoaXZlctEICVRyb290gAGjCwwbVSRudWxs1w0ODxAREhMUFRYXGBkaXxAVVUlDb2xvckNvbXBvbmVudENvdW50V1VJV2hpdGVXVUlBbHBoYVYkY2xhc3NXTlNXaGl0ZVxOU0NvbG9yU3BhY2VeVUlXaGl0ZS1Eb3VibGUQAiI+mZmaIj+AAACAAkMwLjMQBCM/0zMzMzMzM9McHR4fICJaJGNsYXNzbmFtZVgkY2xhc3Nlc1skY2xhc3NoaW50c1dVSUNvbG9yoh8hWE5TT2JqZWN0oSNXTlNDb2xvcgAIABEAGgAkACkAMgA3AEkATABRAFMAVwBdAGwAhACMAJQAmwCjALAAvwDBAMYAywDNANEA0wDcAOMA7gD3AQMBCwEOARcBGQAAAAAAAAIBAAAAAAAAACQAAAAAAAAAAAAAAAAAAAEh",
        "displayP3": "YnBsaXN0MDDUAQIDBAUGBwpYJHZlcnNpb25ZJGFyY2hpdmVyVCR0b3BYJG9iamVjdHMSAAGGoF8QD05TS2V5ZWRBcmNoaXZlctEICVRyb290gAGjCwwfVSRudWxs2Q0ODxAREhMUFRYXGBkaGxwdHl8QFVVJQ29sb3JDb21wb25lbnRDb3VudFdVSUdyZWVuVlVJQmx1ZVdVSUFscGhhVU5TUkdCViRjbGFzc1VVSVJlZFxOU0NvbG9yU3BhY2VeVUlBbHBoYS1Eb3VibGUQBCK+R/KeIr3EgDEiP0zMzU8QFzEuMDkgLTAuMTk1IC0wLjA5NTkgMC44gAIiP4vNiBACIz/pmZmZmZma0yAhIiMkJlokY2xhc3NuYW1lWCRjbGFzc2VzWyRjbGFzc2hpbnRzV1VJQ29sb3KiIyVYTlNPYmplY3ShJ1dOU0NvbG9yAAgAEQAaACQAKQAyADcASQBMAFEAUwBXAF0AcACIAJAAlwCfAKUArACyAL8AzgDQANUA2gDfAPkA+wEAAQIBCwESAR0BJgEyAToBPQFGAUgAAAAAAAACAQAAAAAAAAAoAAAAAAAAAAAAAAAAAAABUA==",
        "systemGreen": "YnBsaXN0MDDUAQIDBAUGBwpYJHZlcnNpb25ZJGFyY2hpdmVyVCR0b3BYJG9iamVjdHMSAAGGoF8QD05TS2V5ZWRBcmNoaXZlctEICVRyb290gAGkCwwlJlUkbnVsbNwNDg8QERITFBUWFxgZGhscHR4fICEiIyRfEBFVSVN5c3RlbUNvbG9yTmFtZV5VSUdyZWVuLURvdWJsZVdVSUFscGhhVVVJUmVkViRjbGFzc18QFVVJQ29sb3JDb21wb25lbnRDb3VudFdVSUdyZWVuVlVJQmx1ZV1VSUJsdWUtRG91YmxlVU5TUkdCXE5TQ29sb3JTcGFjZVxVSVJlZC1Eb3VibGWAAiM/6Pj4+Pj4+SI/gAAAIj5Q0NGAAxAEIj9Hx8giPrKysyM/1lZWVlZWVk8QEDAuMjA0IDAuNzggMC4zNDkQAiM/yhoaGhoaGl8QEHN5c3RlbUdyZWVuQ29sb3LTJygpKistWiRjbGFzc25hbWVYJGNsYXNzZXNbJGNsYXNzaGludHNXVUlDb2xvcqIqLFhOU09iamVjdKEuV05TQ29sb3IACAARABoAJAApADIANwBJAEwAUQBTAFgAXgB3AIsAmgCiAKgArwDHAM8A1gDkAOoA9wEEAQYBDwEUARkBGwEdASIBJwEwAUMBRQFOAWEBaAFzAXwBiAGQAZMBnAGeAAAAAAAAAgEAAAAAAAAALwAAAAAAAAAAAAAAAAAAAaY=",
        "adaptive": "YnBsaXN0MDDUAQIDBAUGBwpYJHZlcnNpb25ZJGFyY2hpdmVyVCR0b3BYJG9iamVjdHMSAAGGoF8QD05TS2V5ZWRBcmNoaXZlctEICVRyb290gAGvEBgLDB07QklQVVthZmxyd32CiI2OlJeanaBVJG51bGzZDQ4PEBESExQVFhcYGBkaFxscXxAVVUlDb2xvckNvbXBvbmVudENvdW50V1VJR3JlZW5WVUlCbHVlV1VJQWxwaGFVTlNSR0JWJGNsYXNzVVVJUmVkXE5TQ29sb3JTcGFjZV8QKlVJRHluYW1pY0FwcERlZmluZWRDb2xvcnNCeVRyYWl0Q29sbGVjdGlvbhAEIgAAAAAiP4AAAEUwIDAgMYASEAKAAtMeHxIgLTpXTlMua2V5c1pOUy5vYmplY3RzrCEiIyQlJicoKSorLIADgAWABoAHgAiACYAKgAuADIANgA6AD6wuLjAuLjMuLjYuOC6AEIAQgBOAEIAQgBSAEIAQgBWAEIAWgBCAF9U8PT4/EhtAQEBBXxA8VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lVXNlckludGVyZmFjZVN0eWxlXxA2VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lRGlzcGxheUdhbXV0XxA/VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lQWNjZXNzaWJpbGl0eUNvbnRyYXN0XxA8VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lVXNlckludGVyZmFjZUxldmVsEAGABNJDREVGWiRjbGFzc25hbWVYJGNsYXNzZXNfEBFVSVRyYWl0Q29sbGVjdGlvbqJHSF8QEVVJVHJhaXRDb2xsZWN0aW9uWE5TT2JqZWN01UpLTE0SG0BOTkFfEDxVSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVVc2VySW50ZXJmYWNlU3R5bGVfEDZVSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVEaXNwbGF5R2FtdXRfED9VSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVBY2Nlc3NpYmlsaXR5Q29udHJhc3RfEDxVSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVVc2VySW50ZXJmYWNlTGV2ZWwQAIAE1FFSUxJATk5BXxA2VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lRGlzcGxheUdhbXV0XxA/VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lQWNjZXNzaWJpbGl0eUNvbnRyYXN0XxA8VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lVXNlckludGVyZmFjZUxldmVsgATVVldYWRIbTk5AQV8QPFVJVHJhaXRDb2xsZWN0aW9uQnVpbHRpblRyYWl0LV9VSVRyYWl0TmFtZVVzZXJJbnRlcmZhY2VTdHlsZV8QNlVJVHJhaXRDb2xsZWN0aW9uQnVpbHRpblRyYWl0LV9VSVRyYWl0TmFtZURpc3BsYXlHYW11dF8QP1VJVHJhaXRDb2xsZWN0aW9uQnVpbHRpblRyYWl0LV9VSVRyYWl0TmFtZUFjY2Vzc2liaWxpdHlDb250cmFzdF8QPFVJVHJhaXRDb2xsZWN0aW9uQnVpbHRpblRyYWl0LV9VSVRyYWl0TmFtZVVzZXJJbnRlcmZhY2VMZXZlbIAE1VxdXl8SG05ATkFfEDxVSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVVc2VySW50ZXJmYWNlU3R5bGVfEDZVSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVEaXNwbGF5R2FtdXRfED9VSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVBY2Nlc3NpYmlsaXR5Q29udHJhc3RfEDxVSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVVc2VySW50ZXJmYWNlTGV2ZWyABNRiY2QSTkBOQV8QNlVJVHJhaXRDb2xsZWN0aW9uQnVpbHRpblRyYWl0LV9VSVRyYWl0TmFtZURpc3BsYXlHYW11dF8QP1VJVHJhaXRDb2xsZWN0aW9uQnVpbHRpblRyYWl0LV9VSVRyYWl0TmFtZUFjY2Vzc2liaWxpdHlDb250cmFzdF8QPFVJVHJhaXRDb2xsZWN0aW9uQnVpbHRpblRyYWl0LV9VSVRyYWl0TmFtZVVzZXJJbnRlcmZhY2VMZXZlbIAE1WdoaWoSG05AQEFfEDxVSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVVc2VySW50ZXJmYWNlU3R5bGVfEDZVSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVEaXNwbGF5R2FtdXRfED9VSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVBY2Nlc3NpYmlsaXR5Q29udHJhc3RfEDxVSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVVc2VySW50ZXJmYWNlTGV2ZWyABNVtbm9wEhtATkBBXxA8VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lVXNlckludGVyZmFjZVN0eWxlXxA2VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lRGlzcGxheUdhbXV0XxA/VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lQWNjZXNzaWJpbGl0eUNvbnRyYXN0XxA8VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lVXNlckludGVyZmFjZUxldmVsgATUc3R1Ek5OTkFfEDZVSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVEaXNwbGF5R2FtdXRfED9VSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVBY2Nlc3NpYmlsaXR5Q29udHJhc3RfEDxVSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVVc2VySW50ZXJmYWNlTGV2ZWyABNV4eXp7EhtAQE5BXxA8VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lVXNlckludGVyZmFjZVN0eWxlXxA2VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lRGlzcGxheUdhbXV0XxA/VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lQWNjZXNzaWJpbGl0eUNvbnRyYXN0XxA8VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lVXNlckludGVyZmFjZUxldmVsgATUfn+AEkBATkFfEDZVSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVEaXNwbGF5R2FtdXRfED9VSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVBY2Nlc3NpYmlsaXR5Q29udHJhc3RfEDxVSVRyYWl0Q29sbGVjdGlvbkJ1aWx0aW5UcmFpdC1fVUlUcmFpdE5hbWVVc2VySW50ZXJmYWNlTGV2ZWyABNWDhIWGEhtOTk5BXxA8VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lVXNlckludGVyZmFjZVN0eWxlXxA2VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lRGlzcGxheUdhbXV0XxA/VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lQWNjZXNzaWJpbGl0eUNvbnRyYXN0XxA8VUlUcmFpdENvbGxlY3Rpb25CdWlsdGluVHJhaXQtX1VJVHJhaXROYW1lVXNlckludGVyZmFjZUxldmVsgATZDQ4PEBGJEhMUFhcXGIqLGhgbXxARVUlTeXN0ZW1Db2xvck5hbWVFMSAwIDCAEYASWHJlZENvbG9y00NEj5CRklskY2xhc3NoaW50c1dVSUNvbG9yopBIoZNXTlNDb2xvctgNDg8QERITFBYXGBiVGhcbRTAgMCAxgBLYDQ4PEBESExQWFxgYmBoXG0UwIDAgMYAS2A0ODxAREhMUFhcYGJsaFxtFMCAwIDGAEtgNDg8QERITFBYXGBieGhcbRTAgMCAxgBLSQ0Shol8QE05TTXV0YWJsZURpY3Rpb25hcnmjo6RIXxATTlNNdXRhYmxlRGljdGlvbmFyeVxOU0RpY3Rpb25hcnkACAARABoAJAApADIANwBJAEwAUQBTAG4AdACHAJ8ApwCuALYAvADDAMkA1gEDAQUBCgEPARUBFwEZARsBIgEqATUBQgFEAUYBSAFKAUwBTgFQAVIBVAFWAVgBWgFnAWkBawFtAW8BcQFzAXUBdwF5AXsBfQF/AYEBjAHLAgQCRgKFAocCiQKOApkCogK2ArkCzQLWAuEDIANZA5sD2gPcA94D5wQgBGIEoQSjBK4E7QUmBWgFpwWpBbQF8wYsBm4GrQavBrgG8QczB3IHdAd/B74H9wg5CHgIegiFCMQI/Qk/CX4JgAmJCcIKBApDCkUKUAqPCsgLCgtJC0sLVAuNC88MDgwQDBsMWgyTDNUNFA0WDSkNPQ1DDUUNRw1QDVcNYw1rDW4NcA14DYkNjw2RDaINqA2qDbsNwQ3DDdQN2g3cDeEN9w37DhEAAAAAAAACAQAAAAAAAAClAAAAAAAAAAAAAAAAAAAOHg=="
    ]
}
