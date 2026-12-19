import Darwin
import Dispatch

/// An app's CPU and memory, as the preview's header shows them. CPU is a rate, so it needs two
/// samples of the same process: the time it used between them over the time that passed.
enum ProcessUsage {
    struct Sample {
        let pid: pid_t
        /// User plus system CPU time, in nanoseconds.
        let cpuTime: UInt64
        /// The footprint Activity Monitor shows as Memory, in bytes.
        let footprint: UInt64
        /// Uptime when the sample was taken, in nanoseconds.
        let takenAt: UInt64
    }

    static func sample(_ pid: pid_t) -> Sample? {
        var info = rusage_info_v2()
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
            }
        }
        guard status == 0 else { return nil }
        return Sample(
            pid: pid,
            cpuTime: nanoseconds(fromTicks: info.ri_user_time + info.ri_system_time),
            footprint: info.ri_phys_footprint,
            takenAt: DispatchTime.now().uptimeNanoseconds)
    }

    /// Percent of one core, as Activity Monitor counts it: 200 is two cores flat out. Nil when the
    /// samples are of different processes or no time passed between them.
    static func cpuPercent(from earlier: Sample, to later: Sample) -> Double? {
        guard earlier.pid == later.pid, later.takenAt > earlier.takenAt else { return nil }
        let used = later.cpuTime >= earlier.cpuTime ? later.cpuTime - earlier.cpuTime : 0
        return Double(used) / Double(later.takenAt - earlier.takenAt) * 100
    }

    /// `ri_user_time` and `ri_system_time` are documented as nanoseconds, but on Apple silicon
    /// they are Mach ticks (41.67 ns each on an M1). On Intel the timebase is 1/1.
    private static func nanoseconds(fromTicks ticks: UInt64) -> UInt64 {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        return ticks * UInt64(timebase.numer) / UInt64(timebase.denom)
    }
}
