import Foundation
import Synchronization

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// CPU and memory of the kinhin process itself, for `kinhin.process.*`. CPU is the share of one
/// core used since the previous sample, so the first sample reports nil rather than a made-up zero.
final class ProcessUsage: Sendable {
    private let previous = Mutex<(cpu: Double, at: ContinuousClock.Instant)?>(nil)

    struct Sample: Sendable, Equatable {
        var cpuUtilization: Double?
        var residentBytes: Int?
    }

    func sample() -> Sample {
        var usage = rusage()
        var cpu: Double?
        if getrusage(Self.selfUsage, &usage) == 0 {
            let seconds =
                Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1e6 + Double(usage.ru_stime.tv_sec)
                + Double(usage.ru_stime.tv_usec) / 1e6
            let now = ContinuousClock.now
            cpu = previous.withLock { state in
                defer { state = (seconds, now) }
                guard let before = state else { return nil }
                let wall = (now - before.at) / .seconds(1)
                guard wall > 0, seconds >= before.cpu else { return nil }
                return (seconds - before.cpu) / wall
            }
        }
        return Sample(cpuUtilization: cpu, residentBytes: Self.residentBytes())
    }

    #if canImport(Darwin)
        private static var selfUsage: Int32 { RUSAGE_SELF }

        private static func residentBytes() -> Int? {
            var info = mach_task_basic_info()
            var count = mach_msg_type_number_t(
                MemoryLayout<mach_task_basic_info>.size / MemoryLayout<integer_t>.size)
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
                }
            }
            return status == KERN_SUCCESS ? Int(info.resident_size) : nil
        }
    #else
        private static var selfUsage: __rusage_who_t { RUSAGE_SELF.rawValue }

        /// The second field of `/proc/self/statm` is the resident set in pages.
        private static func residentBytes() -> Int? {
            // Without statm the resident size is simply not reported.
            guard let statm = try? String(contentsOfFile: "/proc/self/statm", encoding: .utf8) else { return nil }
            let fields = statm.split(separator: " ")
            guard fields.count > 1, let pages = Int(fields[1]) else { return nil }
            return pages * sysconf(Int32(_SC_PAGESIZE))
        }
    #endif
}
