import XCTest
@testable import DockPlus

final class IconScrollTests: XCTestCase {
    // MARK: - ScrollSteps

    func testAWheelNotchIsOneStepHoweverFarItWent() {
        var steps = ScrollSteps()
        XCTAssertEqual(steps.step(delta: -0.1, isPrecise: false, at: 0), 1)
        XCTAssertEqual(steps.step(delta: 12, isPrecise: false, at: 1), -1)
    }

    func testATrackpadStepsOnceTheFingersHaveTravelledFarEnough() {
        var steps = ScrollSteps()
        XCTAssertEqual(steps.step(delta: -20, isPrecise: true, at: 0), 0)
        XCTAssertEqual(steps.step(delta: -9, isPrecise: true, at: 0.01), 0)
        XCTAssertEqual(steps.step(delta: -1, isPrecise: true, at: 0.02), 1)
    }

    func testStepsKeepTheirDistance() {
        var steps = ScrollSteps()
        XCTAssertEqual(steps.step(delta: -1, isPrecise: false, at: 5), 1)
        XCTAssertEqual(steps.step(delta: -1, isPrecise: false, at: 5.1), 0)
        XCTAssertEqual(steps.step(delta: -1, isPrecise: false, at: 5.25), 1)
    }

    func testRestartForgetsTheTravelSoFar() {
        var steps = ScrollSteps()
        XCTAssertEqual(steps.step(delta: -29, isPrecise: true, at: 0), 0)
        steps.restart()
        XCTAssertEqual(steps.step(delta: -29, isPrecise: true, at: 0.01), 0)
    }

    /// Fingers resting on the trackpad report zero, which is no direction at all.
    func testNoTravelIsNoStep() {
        var steps = ScrollSteps()
        XCTAssertEqual(steps.step(delta: 0, isPrecise: false, at: 0), 0)
    }

    // MARK: - window(after:by:isFrontmost:)

    func testAnAppBehindComesForwardWithItsFrontWindow() {
        XCTAssertEqual(DockModel.window(after: [30, 10, 20], by: 1, isFrontmost: false), 30)
    }

    /// Each raise puts its window on top, so the list is reordered between steps.
    func testSteppingVisitsEveryWindow() {
        XCTAssertEqual(DockModel.window(after: [10, 20, 30], by: 1, isFrontmost: true), 20)
        XCTAssertEqual(DockModel.window(after: [20, 10, 30], by: 1, isFrontmost: true), 30)
        XCTAssertEqual(DockModel.window(after: [30, 20, 10], by: 1, isFrontmost: true), 10)
    }

    func testSteppingBackWrapsAround() {
        XCTAssertEqual(DockModel.window(after: [10, 20, 30], by: -1, isFrontmost: true), 30)
    }

    func testNowhereToGo() {
        XCTAssertNil(DockModel.window(after: [], by: 1, isFrontmost: false))
        XCTAssertNil(DockModel.window(after: [10], by: 1, isFrontmost: true))
    }
}
