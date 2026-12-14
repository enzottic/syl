import SwiftUI
import XCTest

@MainActor
final class ExpenseEntrySheetLayoutTests: XCTestCase {
    func testFooterStaysAtTheBottomWhileTheSheetShrinks() async {
        let button = ButtonMarker()
        let ready = expectation(description: "Page measured")
        let sheet = ExpenseEntrySheetLayout(step: 0, expandsForOverlay: false, onDismissAttempt: {}) {
            Text("Short page")
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { _ in ready.fulfill() }
        } footer: {
            button.frame(height: 44)
        }

        let host = UIHostingController(rootView: sheet)
        host.safeAreaRegions = []
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 560))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        await fulfillment(of: [ready], timeout: 3)
        XCTAssertNotNil(button.view.window)

        func bottomInset(at height: CGFloat) -> CGFloat {
            window.frame.size.height = height
            host.view.frame = window.bounds
            window.layoutIfNeeded()
            let frame = button.view.convert(button.view.bounds, to: window)
            XCTAssertTrue(window.bounds.contains(frame))
            return height - frame.maxY
        }

        // The new page is already short while UIKit is still animating the old, taller sheet.
        XCTAssertEqual(bottomInset(at: 520), bottomInset(at: 320), accuracy: 1)
    }

    private struct ButtonMarker: UIViewRepresentable {
        let view = UIView()
        func makeUIView(context: Context) -> UIView { view }
        func updateUIView(_ uiView: UIView, context: Context) {}
    }
}
