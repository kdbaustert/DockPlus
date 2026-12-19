import XCTest
@testable import DockPlus

@MainActor
final class SettingsSliderTypingTests: XCTestCase {
    func testReadsTheLeadingNumberWithOrWithoutItsUnit() {
        let percent: (Double) -> String = { "\(Int($0))%" }
        XCTAssertEqual(SettingsSlider.typedValue("60", range: 0...100, step: 1, format: percent), 60)
        XCTAssertEqual(SettingsSlider.typedValue(" 60%", range: 0...100, step: 1, format: percent), 60)
        XCTAssertEqual(SettingsSlider.typedValue("0.5s", range: 0...2, step: 0.1, format: nil), 0.5)
        // Out of range is passed on; the slider's binding clamps it.
        XCTAssertEqual(SettingsSlider.typedValue("-5", range: 0...100, step: 1, format: percent), -5)
    }

    func testReadsALabelTheSliderShows() {
        let reach: (Double) -> String = { ["Narrow", "Medium", "Wide", "Widest"][min(max(Int($0), 1), 4) - 1] }
        XCTAssertEqual(SettingsSlider.typedValue("wide", range: 1...4, step: 1, format: reach), 3)
        let delay: (Double) -> String = { $0 == 0 ? "None" : String(format: "%.1fs", $0) }
        XCTAssertEqual(SettingsSlider.typedValue("None", range: 0...2, step: 0.1, format: delay), 0)
    }

    func testRejectsTextThatIsNeitherANumberNorALabel() {
        XCTAssertNil(SettingsSlider.typedValue("", range: 0...100, step: 1, format: nil))
        XCTAssertNil(SettingsSlider.typedValue("abc", range: 0...100, step: 1, format: { "\(Int($0))%" }))
        XCTAssertNil(SettingsSlider.typedValue("nan", range: 0...100, step: 1, format: nil))
    }
}
