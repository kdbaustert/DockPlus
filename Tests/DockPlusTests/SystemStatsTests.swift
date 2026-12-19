import Darwin
import XCTest
@testable import DockPlus

/// The system stats tile's figures, from the host's tick counters and page counts.
final class SystemStatsTests: XCTestCase {
    private let page: UInt64 = 16_384
    private let gigabyte: UInt64 = 1 << 30

    func testQuarterOfTheTicksBusyIsTwentyFivePercent() {
        let percent = SystemStats.cpuPercent(
            from: .init(busy: 1_000, idle: 5_000), to: .init(busy: 1_100, idle: 5_300))
        XCTAssertEqual(percent, 25)
    }

    func testNoTicksBetweenSamplesHasNoRate() {
        let ticks = SystemStats.CPUTicks(busy: 10, idle: 20)
        XCTAssertNil(SystemStats.cpuPercent(from: ticks, to: ticks))
    }

    /// The counters are 32-bit; past the top they start again from zero.
    func testWrappedCountersStillGiveTheRate() {
        let percent = SystemStats.cpuPercent(
            from: .init(busy: UInt32.max - 49, idle: UInt32.max - 49), to: .init(busy: 50, idle: 50))
        XCTAssertEqual(percent, 50)
    }

    /// App memory, wired and compressed count; the file cache and free pages do not.
    func testMemoryCountsAppWiredAndCompressedPages() {
        var vm = vm_statistics64()
        vm.internal_page_count = natural_t(4 * gigabyte / page)
        vm.purgeable_count = natural_t(gigabyte / page)
        vm.wire_count = natural_t(2 * gigabyte / page)
        vm.compressor_page_count = natural_t(gigabyte / page)
        vm.external_page_count = natural_t(5 * gigabyte / page)
        vm.free_count = natural_t(gigabyte / page)
        XCTAssertEqual(SystemStats.memoryPercent(vm, pageSize: page, physical: 16 * gigabyte), 38)
    }

    func testMemoryWithNoRAMHasNoPercent() {
        XCTAssertNil(SystemStats.memoryPercent(vm_statistics64(), pageSize: page, physical: 0))
    }

    func testReadsThisMac() throws {
        let earlier = try XCTUnwrap(SystemStats.cpuTicks())
        XCTAssertGreaterThan(earlier.busy &+ earlier.idle, 0)
        let memory = try XCTUnwrap(SystemStats.memoryPercent())
        XCTAssertTrue((1...100).contains(memory))
    }
}
