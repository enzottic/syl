import SwiftUI

enum LayoutIdiom {
    /// iPad and Mac show wide layouts and edit expenses in a sheet.
    static var isWide: Bool {
        #if os(macOS)
        true
        #else
        UIDevice.current.userInterfaceIdiom == .pad
        #endif
    }
}
