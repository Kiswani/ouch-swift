#if os(iOS)
import XCTest
import UIKit
@testable import AstraTest

/// The floating Report button opens the report wherever it's tapped, not only on its text.
final class ButtonHitTests: XCTestCase {
    @MainActor func testWholePillIsTappable() {
        let w = OverlayWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let c = OverlayController()
        w.rootViewController = c
        w.isHidden = false
        c.view.frame = w.bounds
        c.view.setNeedsLayout(); c.view.layoutIfNeeded()
        let f = c.button.frame
        XCTAssertGreaterThanOrEqual(f.height, 44, "Apple's minimum tap size")
        let points = [
            CGPoint(x: f.minX + 3, y: f.midY), CGPoint(x: f.maxX - 3, y: f.midY),
            CGPoint(x: f.midX, y: f.minY + 2), CGPoint(x: f.midX, y: f.maxY - 2),
            CGPoint(x: f.minX - 5, y: f.midY), CGPoint(x: f.midX, y: f.midY),
        ]
        for p in points { XCTAssertTrue(w.hitTest(p, with: nil) === c.button, "tap at \(p) should reach the button") }
        XCTAssertNil(w.hitTest(CGPoint(x: 20, y: 300), with: nil), "touches elsewhere go to the app")
    }
}
#endif
