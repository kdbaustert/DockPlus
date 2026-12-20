import CoreGraphics
import XCTest
@testable import DockPlus

final class WindowSnapTests: XCTestCase {
    /// An odd width: the halves meet with no gap and no overlap.
    func testHalvesShareTheDisplayClearOfTheMenuBar() {
        let visible = CGRect(x: 1440, y: 30, width: 1511, height: 950)
        XCTAssertEqual(WindowSnap.leftHalf.frame(in: visible), CGRect(x: 1440, y: 30, width: 755, height: 950))
        XCTAssertEqual(WindowSnap.rightHalf.frame(in: visible), CGRect(x: 2195, y: 30, width: 756, height: 950))
        XCTAssertEqual(WindowSnap.fill.frame(in: visible), visible)
    }
}
