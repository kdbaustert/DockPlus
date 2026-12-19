import Darwin
import Foundation

/// The whole Mac's CPU and memory, as Activity Monitor counts them. Pure, for the tests: the
/// readings come in as plain numbers.
enum SystemStats {
    /// The CPU tick counters summed over all cores, since boot.
    struct CPUTicks: Equatable {
        let busy: UInt32
        let idle: UInt32
    }

    /// Percent of all cores together, 0...100: the busy share of the ticks between two samples. Nil
    /// when no tick passed. The counters are 32-bit and wrap, so the deltas wrap with them.
    static func cpuPercent(from earlier: CPUTicks, to later: CPUTicks) -> Int? {
        let busy = UInt64(later.busy &- earlier.busy)
        let total = busy + UInt64(later.idle &- earlier.idle)
        guard total > 0 else { return nil }
        return Int((Double(busy) / Double(total) * 100).rounded())
    }

    /// Activity Monitor's Memory Used, as a percent of the RAM: app memory (anonymous pages that
    /// are not purgeable) plus wired plus compressed. The file cache is free memory to macOS, so
    /// "everything but free pages" read 95% or more on any Mac that had been up a while.
    static func memoryPercent(_ vm: vm_statistics64, pageSize: UInt64, physical: UInt64) -> Int? {
        guard physical > 0 else { return nil }
        let app = UInt64(vm.internal_page_count) - min(UInt64(vm.purgeable_count), UInt64(vm.internal_page_count))
        let used = (app + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)) * pageSize
        return min(Int((Double(used) / Double(physical) * 100).rounded()), 100)
    }

    /// Asked once: each `mach_host_self()` call adds a reference to the port that is never given
    /// back.
    private static let host = mach_host_self()

    static func cpuTicks() -> CPUTicks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }
        let ticks = info.cpu_ticks
        return CPUTicks(busy: ticks.0 &+ ticks.1 &+ ticks.3, idle: ticks.2)
    }

    static func memoryPercent() -> Int? {
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        // The kernel's page size, which the counts are in: 16 KB on Apple silicon.
        var pageSize: vm_size_t = 0
        guard status == KERN_SUCCESS, host_page_size(host, &pageSize) == KERN_SUCCESS else { return nil }
        return memoryPercent(vm, pageSize: UInt64(pageSize), physical: ProcessInfo.processInfo.physicalMemory)
    }
}

extension WidgetsModel {
    // MARK: - System stats (Mach host statistics)
    //
    // Polled: macOS announces neither figure. Each read is a Mach call per figure, and a tile
    // repaints only when a rounded percent changes.

    /// Activity Monitor's own default is 5 s; 2 s keeps the tile feeling live for half a wakeup a
    /// second, and none while the dock is out of sight.
    private static let systemStatsInterval: TimeInterval = 2

    /// One timer for both tiles, reading only the figures whose tile shows.
    func configureSystemStats() {
        systemStatsTimer?.invalidate()
        systemStatsTimer = nil
        if !shows(\.showsCPU) {
            cpuTicks = nil
            cpuPercent = nil
        }
        if !shows(\.showsMemory) { memoryPercent = nil }
        guard shows(\.showsCPU) || shows(\.showsMemory) else { return }
        readSystemStats()
        guard !isPaused else { return }
        let timer = Timer(timeInterval: Self.systemStatsInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.readSystemStats() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        systemStatsTimer = timer
    }

    /// The CPU figure needs the previous sample, so the first read after its tile turns on gives none,
    /// and it shows from the next one.
    private func readSystemStats() {
        if shows(\.showsCPU) {
            let ticks = SystemStats.cpuTicks()
            var cpu: Int?
            if let earlier = cpuTicks, let ticks { cpu = SystemStats.cpuPercent(from: earlier, to: ticks) }
            cpuTicks = ticks
            if cpu != cpuPercent { cpuPercent = cpu }
        }
        if shows(\.showsMemory) {
            let memory = SystemStats.memoryPercent()
            if memory != memoryPercent { memoryPercent = memory }
        }
    }

    private func shows(_ isOn: KeyPath<DockSettings, Bool>) -> Bool {
        settings[keyPath: isOn] && widgetsOnBar || isPreviewing
    }
}
