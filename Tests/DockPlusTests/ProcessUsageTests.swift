import XCTest
@testable import DockPlus

/// The preview header's CPU figure, from two samples of one process.
final class ProcessUsageTests: XCTestCase {
    private func sample(pid: pid_t = 42, cpu: UInt64, at time: UInt64) -> ProcessUsage.Sample {
        ProcessUsage.Sample(pid: pid, cpuTime: cpu, footprint: 0, takenAt: time)
    }

    func testHalfACoreIsFiftyPercent() {
        let percent = ProcessUsage.cpuPercent(from: sample(cpu: 0, at: 0), to: sample(cpu: 500, at: 1_000))
        XCTAssertEqual(percent, 50)
    }

    /// Activity Monitor's scale: two busy cores read 200%, not 100%.
    func testTwoCoresIsTwoHundredPercent() {
        let percent = ProcessUsage.cpuPercent(from: sample(cpu: 0, at: 0), to: sample(cpu: 2_000, at: 1_000))
        XCTAssertEqual(percent, 200)
    }

    func testDifferentProcessesHaveNoRate() {
        XCTAssertNil(ProcessUsage.cpuPercent(from: sample(pid: 1, cpu: 0, at: 0), to: sample(pid: 2, cpu: 10, at: 10)))
    }

    func testNoTimeBetweenSamplesHasNoRate() {
        XCTAssertNil(ProcessUsage.cpuPercent(from: sample(cpu: 0, at: 5), to: sample(cpu: 10, at: 5)))
    }

    /// A pid reused by a new process starts its CPU time again; that reads as idle, not a wrap.
    func testCPUTimeGoingBackwardsIsZero() {
        XCTAssertEqual(ProcessUsage.cpuPercent(from: sample(cpu: 100, at: 0), to: sample(cpu: 10, at: 10)), 0)
    }

    func testSamplesThisProcess() throws {
        let current = try XCTUnwrap(ProcessUsage.sample(getpid()))
        XCTAssertGreaterThan(current.footprint, 0)
        XCTAssertGreaterThan(current.cpuTime, 0)
    }
}
